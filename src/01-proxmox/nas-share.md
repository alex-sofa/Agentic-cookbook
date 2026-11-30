# Mounting a NAS share

**Problem:** Unprivileged LXCs cannot mount NFS/CIFS themselves. A plain host mount belongs to root and is not writable from the container, because host root maps to `nobody` there.

**Solution:** Mount each share once on the host with an owner that maps into the container, bind-mount it, and give the service users a shared group. This is the default for unprivileged LXCs. A VM mounts directly. [Privileged LXCs](nas-share-rclone.md) are an exception, see the comparison below.

## Unprivileged vs. privileged

Unprivileged is the safer choice and also the easier one for SMB. Use privileged only when a workload requires it.

| | Unprivileged | Privileged |
|---|---|---|
| Container root on the host | UID 100000, no rights | UID 0, full root |
| Impact of a container escape | Unprivileged host user | Root on the Proxmox host |
| Isolation barrier | User namespace, seccomp, AppArmor | seccomp and AppArmor only |
| SMB credentials | On the host, outside the container | Inside the container (mount feature or rclone config) |
| Kernel `mount -t cifs` in the container | Not possible | Blocked by seccomp, or needs `features: mount=cifs` (weakens isolation) |
| Working SMB route | Host mount plus bind mount | rclone FUSE, or the mount feature |
| Access control | Group on the host mapping, per bind mount | Whatever the container's root does |

- **Security:** an agent in a privileged container that breaks out owns the host. Enabling `mount=cifs` or adding capabilities widens that further. In an unprivileged container the same break-out lands as a harmless host user.
- **Credentials:** with the host mount, the container never sees the SMB password. It only sees the mounted files. With a privileged container, the password sits in `fstab` or `rclone.conf` inside it.
- **Blast radius:** the container can reach whatever the bind mount exposes. Use a dedicated NAS user with rights on that share only, and add `ro=1` to the mount point when the agent only reads.
- **Recommendation:** unprivileged with host mount by default. Privileged with [rclone](nas-share-rclone.md) only when the workload forces it. Never privileged for agents that run untrusted code.

## VM

`/etc/fstab`:
```
<NAS-IP>:/volume1/data  /mnt/nas  nfs   ro,_netdev,nofail  0 0
//<NAS-IP>/data         /mnt/nas  cifs  ro,credentials=/root/.smbcred,uid=1000,gid=1000,_netdev,nofail  0 0
```

## Unprivileged LXC: host mount with a shared group

Container root is host UID 100000. Container group 10000 is host GID 110000. Mount with that owner and mode `0770`. Every container user in group `lxc_shares` (GID 10000) can then read and write. One mount per share, usable from several containers.

### Script

Run on the Proxmox host. Prerequisite: `/root/.smbcred` (see below).

```
nas-mount.sh <CTID> //<NAS-IP>/<share> [user|auto|-] [mpN] [ro]
nas-mount.sh 105 //nas/media                  # user = first regular user in the CT
nas-mount.sh 105 //nas/media jellyfin mp1 ro  # explicit user, mount point and read-only
nas-mount.sh 105 //nas/media -                # no user (service runs as root)
```

```bash
{{#include ../../tools/nas-mount.sh}}
```

### By hand

Set the variables once on the host:
```bash
CTID=<CTID>
SHARE=<share>
CT_MP=mp0                # next free index
```

1. Credentials (`nano` keeps the password out of the shell history):
   ```bash
   nano /root/.smbcred
   ```
   ```
   username=<nas-user>
   password=<nas-password>
   ```
   ```bash
   chmod 600 /root/.smbcred
   mkdir -p /mnt/lxc_shares/$SHARE
   ```

2. fstab, one line:
   ```bash
   nano /etc/fstab
   ```
   ```
   //<NAS-IP>/<share> /mnt/lxc_shares/<share> cifs credentials=/root/.smbcred,uid=100000,gid=110000,dir_mode=0770,file_mode=0770,vers=3.0,_netdev,nofail,x-systemd.automount,noatime 0 0
   ```
   ```bash
   systemctl daemon-reload
   systemctl start "$(systemd-escape -p --suffix=automount /mnt/lxc_shares/$SHARE)"
   findmnt /mnt/lxc_shares/$SHARE      # cifs, uid=100000, gid=110000
   ```

3. Checks. Find the first regular user and a free mount point index:
   ```bash
   pct config $CTID | grep -E '^(mp[0-9]+|unprivileged|hostname)'
   CT_USER=$(pct exec $CTID -- getent passwd | awk -F: '$3>=1000 && $3<65534 {print $1; exit}')
   echo $CT_USER
   ```

4. Group, bind mount, restart:
   ```bash
   # Skip the next two lines if CT_USER is empty (service runs as root)
   pct exec $CTID -- groupadd -g 10000 lxc_shares
   pct exec $CTID -- usermod -aG lxc_shares $CT_USER
   pct set $CTID -$CT_MP /mnt/lxc_shares/$SHARE,mp=/mnt/$SHARE,backup=0
   pct reboot $CTID
   ```

5. Test:
   ```bash
   pct exec $CTID -- ls -ln /mnt/$SHARE      # group 10000
   pct exec $CTID -- su -s /bin/sh $CT_USER -c "touch /mnt/$SHARE/.t && rm /mnt/$SHARE/.t"
   ```

### Notes

- `x-systemd.automount` mounts on first access. After `daemon-reload` the automount unit may need one manual `systemctl start`; after a reboot systemd arms it itself.
- The GUI cannot create bind mounts of host paths. Use `pct set`.
- Root in the container needs no group, it owns the mount. If the check finds no user, everything runs as root: skip the group steps.
- Docker in the container: add `--group-add 10000` (`group_add: [10000]` in compose). A host-side `usermod` does not apply.
- `backup=0` keeps vzdump from backing up the NAS data with the container. `ro=1` makes the share read-only for that container.
- Use the hostname only if the host resolves it (`getent hosts nas`), otherwise the IP.
- Troubleshooting: `mount /mnt/lxc_shares/<share>` shows the real error. `mount error(13)`: credentials or domain. `(112)` or `(95)`: change `vers=` to `2.1` or `3.1.1`. `Permission denied` in the container: `id <user>` must list `lxc_shares`.
- **NFS:** owner options don't exist; set *all squash* on the NAS to the owning user, or use the 1:1 idmap. SMB is simpler because the mount options set ownership.

## Unprivileged LXC: 1:1 idmap

Makes CT UID 1000 equal host UID 1000 (useful for NFS or many containers). `/etc/pve/lxc/<CTID>.conf`:
```
lxc.idmap: u 0 100000 1000
lxc.idmap: g 0 100000 1000
lxc.idmap: u 1000 1000 1
lxc.idmap: g 1000 1000 1
lxc.idmap: u 1001 101001 64535
lxc.idmap: g 1001 101001 64535
```
Add `root:1000:1` to `/etc/subuid` and `/etc/subgid`. Then mount on the host with `uid=1000,gid=1000`.

## When to use a privileged LXC

Rarely. A break-out from a privileged container gives root on the host, so Proxmox recommends unprivileged containers. Privileged is justified when:

- the container runs a kernel NFS or Samba server,
- the container must do kernel mounts itself and the host mount plus bind mount is not an option,
- software needs capabilities that single `lxc.cap` or device settings cannot grant,
- you import an existing container whose files are owned by real UIDs and do not want to shift them.

These do **not** need privileges: Docker (`nesting=1`, `keyctl=1`), GPU passthrough (device nodes and GIDs), VPNs (TUN, see below) and NAS shares (this recipe). For agents that run untrusted code, use an unprivileged LXC, or a VM if a kernel feature is required.

## Privileged LXC

A kernel mount is blocked by seccomp even with `pct set <CTID> -features mount=nfs\;cifs`. Use [rclone over FUSE](nas-share-rclone.md).

## TUN in an unprivileged LXC (e.g. Tailscale)

`/etc/pve/lxc/<CTID>.conf`:
```
lxc.cgroup2.devices.allow: c 10:200 rwm
lxc.mount.entry: /dev/net/tun dev/net/tun none bind,create=file
```

## References

- [Proxmox: bind mount points](https://pve.proxmox.com/wiki/Linux_Container#_bind_mount_points)
- [Proxmox: Unprivileged LXC containers](https://pve.proxmox.com/wiki/Unprivileged_LXC_containers)
- [Proxmox forum: Tutorial – Unprivileged LXCs, mount CIFS shares](https://forum.proxmox.com/threads/tutorial-unprivileged-lxcs-mount-cifs-shares.101795/)
- [Tailscale in LXC containers](https://tailscale.com/kb/1130/lxc-unprivileged)
