# Asustor NAS: HDD hibernation fix

This document records why the HDDs did not stay in hibernation, what fixed it, the scripts involved, and the checks to repeat after changes.

## System layout

ADM mirrors its system and swap partitions across every installed disk. Any write to them wakes every disk that holds a member.

| Device | Type | Role |
|---|---|---|
| sdb | SSD (931 GB) | md1 = volume1; partitions 2/3 = system/swap members |
| sdc | HDD (3.7 TB) | md2 = volume2 (RAID1 with sdd) |
| sdd | HDD (3.7 TB) | md2 = volume2 (RAID1 with sdc), added 2026-11-27 |
| sda | HDD (16 TB) | not in any array (external or uninitialised — check) |
| md0 | RAID1 | ADM system, mounted at `/volume0` (`/usr/builtin` links here) |
| md126 | RAID1 | swap |

Check whether a disk is an SSD with `cat /sys/block/sdX/queue/rotational` (0 = SSD, 1 = HDD).

## Root cause

ADM writes small amounts to md0 regularly; each write woke the HDDs through their md0 members.

Writers found on md0:

- `etc/log/log.sqlite` – system log, connection log (SMB logins) and hibernation log
- `etc/defender/*`, `etc/ipblock/ipblock.conntrack` – ADM Defender, on logins and connections
- `etc/login/*`, `usr/etc/myprofile.conf`, `etc/desktop/<user>` – ADM web UI sessions

Ruled out: Samba itself, DHCP (lease and `/var` live in RAM), swap (unused), ADM update check (no disk writes while up to date).

Remaining wake-ups (1–3 per day) come from global `sync` calls by ADM processes. `sync` flushes every block device, including volume2, even when nothing is dirty. No safe fix exists; accepted.

## Fix

Remove all HDD partitions from md0 and md126 so system and swap writes land only on the SSD. The HDDs then wake only when volume2 is accessed (or on `sync`).

Manual removal (example for sdc and sdd):

```sh
sudo swapoff /dev/md126 2>/dev/null
sudo mdadm /dev/md0   --fail /dev/sdc2 --remove /dev/sdc2
sudo mdadm /dev/md0   --fail /dev/sdd2 --remove /dev/sdd2
sudo mdadm /dev/md126 --fail /dev/sdc3 --remove /dev/sdc3
sudo mdadm /dev/md126 --fail /dev/sdd3 --remove /dev/sdd3
cat /proc/mdstat   # md0 and md126: only sdb, [4/1] [U___]
```

ADM connection logging was switched off during diagnosis; with md0 on the SSD it can be switched on again.

## Scripts

### Boot hook

ADM runs `/usr/local/etc/init.d/S??*` with `start` at boot and `K??*` with `stop` at shutdown (`/etc/script/rcS.pluginsfs`, `rcK.pluginsfs`). The folder is `/volume1/.@plugins/etc/init.d` and survives reboots. Do not use a `.sh` extension (such scripts are sourced into the loop).

### S98md0ssd – keep system and swap mirrors on SSDs

Removes every HDD member from md0 and md126 at boot. Never removes the last SSD member. Covers future HDDs automatically.

Path: `/volume1/.@plugins/etc/init.d/S98md0ssd`

```sh
#!/bin/sh
# Keep ADM system (md0) and swap (md126) mirrors on SSDs only.
[ "$1" = start ] || exit 0
sleep 60                                  # let ADM finish its RAID setup
swapoff /dev/md126 2>/dev/null
for md in md0 md126; do
  ssd=0
  for p in $(ls /sys/block/$md/slaves); do
    d=$(echo $p | sed 's/[0-9]*$//')
    [ "$(cat /sys/block/$d/queue/rotational)" = 0 ] && ssd=$((ssd+1))
  done
  [ $ssd -ge 1 ] || continue              # never remove the last copy
  for p in $(ls /sys/block/$md/slaves); do
    d=$(echo $p | sed 's/[0-9]*$//')
    [ "$(cat /sys/block/$d/queue/rotational)" = 1 ] && \
      mdadm /dev/$md --fail /dev/$p --remove /dev/$p
  done
done
```

Install and run immediately:

```sh
sudo chmod +x /volume1/.@plugins/etc/init.d/S98md0ssd
sudo /usr/local/etc/init.d/S98md0ssd start
cat /proc/mdstat
```

### iowatch.sh – log disk I/O per device (diagnosis)

Logs one line per 20 s interval with I/O, and the md0 files changed in that interval. Runs in RAM; lost on reboot. Compares only completed reads (field 1) and writes (field 5) of `/sys/block/*/stat`; other fields change without real I/O.

```sh
#!/bin/sh
LOG=/tmp/iowatch.log
DEVS="sdc sdd md0 md2"                    # HDDs and arrays to watch
get() { awk '{print $1, $5}' /sys/block/$1/stat; }
for d in $DEVS; do eval "p_$d=\"$(get $d)\""; done
touch /tmp/iowatch.stamp
while sleep 20; do
  line=""
  for d in $DEVS; do
    c="$(get $d)"; eval "p=\$p_$d"
    if [ "$c" != "$p" ]; then
      set -- $p; r0=$1; w0=$2; set -- $c
      line="$line $d:r+$(($1-r0))/w+$(($2-w0))"
      eval "p_$d=\"$c\""
    fi
  done
  if [ -n "$line" ]; then
    echo "$(date '+%F %T')$line" >> $LOG
    case "$line" in *md0:*)
      find /volume0 -xdev -newer /tmp/iowatch.stamp -type f 2>/dev/null \
        | sed 's/^/    md0 file: /' >> $LOG ;;
    esac
    touch /tmp/iowatch.stamp
  fi
done
```

Start, read and stop:

```sh
sudo sh -c 'nohup sh /tmp/iowatch.sh >/dev/null 2>&1 &'
cat /tmp/iowatch.log
sudo pkill -f iowatch.sh
```

Reading the log:

| Entry | Meaning |
|---|---|
| `md0` with `md0 file:` lines | system write; an HDD member is back in md0 |
| `md2` reads | volume2 accessed (app, indexer, client) |
| `md2`/`sdc` small writes, no reads | global `sync` (accepted) |
| `sdc` alone | direct disk access, e.g. SMART query |

### Optional: S99ramdirs – frequently written md0 dirs in RAM

Not needed while md0 is SSD-only. Kept as fallback if md0 must stay on HDDs.

```sh
#!/bin/sh
DIRS="/volume0/usr/builtin/etc/log /volume0/usr/builtin/etc/ipblock"
RAM=/dev/shm/ramdirs
RAW=/dev/shm/v0raw                        # un-overlaid view of md0 for syncing back
case "$1" in
start)
  mkdir -p "$RAW"
  grep -q " $RAW " /proc/mounts || mount --bind /volume0 "$RAW"
  for d in $DIRS; do
    grep -q " $d " /proc/mounts && continue
    mkdir -p "$RAM$d"; cp -a "$d/." "$RAM$d/"; mount --bind "$RAM$d" "$d"
  done ;;
sync|stop)
  for d in $DIRS; do cp -a "$RAM$d/." "$RAW${d#/volume0}/"; done ;;
esac
```

Install as `S99ramdirs`, link `K01ramdirs` to it. Verify that `/dev/shm/v0raw` shows the on-disk files (if `/proc/self/mountinfo` shows `shared:` for `/volume0`, add `--make-private`). Do not move Samba's private dir or UI-managed config to RAM.

## Checks

Repeat these after reboots, ADM updates and hardware changes.

| When | Command | Expected |
|---|---|---|
| After reboot, ADM update, disk change | `cat /proc/mdstat` | md0 and md126 contain only SSD partitions |
| Occasionally | `cat /sys/block/sdc/stat; sudo touch /volume0/.t; sudo rm /volume0/.t; sleep 15; cat /sys/block/sdc/stat` | write field (5th) unchanged |
| On new wake-ups | ADM System Log (hibernation entries) + `iowatch.sh` | see table above |
| Boot hook present | `ls -l /volume1/.@plugins/etc/init.d/` | `S98md0ssd` executable |

Do not use `sync` in tests; it writes to every disk.

## Adding or replacing disks

ADM puts system and swap partitions on every new disk and may re-add old HDD members.

1. Add the disk in ADM; wait for any volume sync to finish (`cat /proc/mdstat`).
2. Run `sudo /usr/local/etc/init.d/S98md0ssd start`, or remove the new partitions 2/3 manually.
3. A new SSD can stay in md0/md126: it adds system redundancy without waking HDDs.

Volume2 is RAID1 (sdc + sdd): any access wakes both HDDs.

## Risk and backup

The system now exists only on the SSD. If it fails, the NAS cannot boot from the HDDs (their system copies are outdated).

- Export ADM settings (Settings → Backup and Restore → Export) after configuration changes.
- Monthly, refresh one HDD copy (wakes that disk once):

```sh
sudo mdadm /dev/md0 --add /dev/sdc2
cat /proc/mdstat        # wait for [UU__]
sudo mdadm /dev/md0 --fail /dev/sdc2 --remove /dev/sdc2
```

## Open items

- sda (16 TB, not in any array): check whether it is external (`readlink -f /sys/block/sda` contains `usb`). External disks have a separate hibernation setting under Energy Control.
- `sync`-induced wake-ups (1–3 per day): accepted. Alternatives (`nobarrier`, read-only volume2) risk data or break normal use.
- ADM update check (`RunADMUpdateEveryday.sh`) runs daily after a random delay of up to 24 h regardless of notification settings. Harmless while up to date; can be pinned to midnight by setting `WAIT_SECONDS_MAX=60` in the crontab line via a boot script.
