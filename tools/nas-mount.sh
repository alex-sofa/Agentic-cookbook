#!/usr/bin/env bash
# Mount an SMB share on the Proxmox host and bind-mount it into an unprivileged LXC.
# Usage: nas-mount.sh <CTID> <//NAS/share> [user|auto|-] [mpN] [ro]
# user: container user to add to the group; default auto = first regular user (UID >= 1000); - = none
# Run on the Proxmox host. Needs /root/.smbcred (username=, password=).
set -euo pipefail

CTID=${1:?CTID}; SHARE=${2:?//NAS/share}; CT_USER=${3:-auto}; MP=${4:-auto}; RO=${5:-}
NAME=$(basename "$SHARE")
HOST_DIR=/mnt/lxc_shares/$NAME
CT_GID=10000                      # group lxc_shares inside the container
HOST_UID=100000                   # container root
HOST_GID=$((100000 + CT_GID))     # container group 10000

[ -f /root/.smbcred ] || { echo "Missing /root/.smbcred" >&2; exit 1; }
pct status "$CTID" | grep -q running || { echo "CT $CTID must be running" >&2; exit 1; }
pct config "$CTID" | grep -q '^unprivileged: 1' || { echo "CT $CTID is not unprivileged" >&2; exit 1; }

# Host mount (automount, mounts on first access)
mkdir -p "$HOST_DIR"
grep -qs " $HOST_DIR " /etc/fstab || echo "$SHARE $HOST_DIR cifs credentials=/root/.smbcred,uid=$HOST_UID,gid=$HOST_GID,dir_mode=0770,file_mode=0770,vers=3.0,_netdev,nofail,x-systemd.automount,noatime 0 0" >> /etc/fstab
systemctl daemon-reload
systemctl start "$(systemd-escape -p --suffix=automount "$HOST_DIR")"
ls "$HOST_DIR" >/dev/null   # triggers the mount

# Group and service user inside the container
pct exec "$CTID" -- sh -c "getent group lxc_shares >/dev/null || groupadd -g $CT_GID lxc_shares"
if [ "$CT_USER" = auto ]; then
  CT_USER=$(pct exec "$CTID" -- getent passwd | awk -F: '$3>=1000 && $3<65534 {print $1; exit}')
fi
if [ -n "$CT_USER" ] && [ "$CT_USER" != "-" ]; then
  pct exec "$CTID" -- usermod -aG lxc_shares "$CT_USER"
  echo "Added $CT_USER to lxc_shares"
fi

# Bind mount: next free mpN unless given
if [ "$MP" = auto ]; then
  i=0; while pct config "$CTID" | grep -q "^mp$i:"; do i=$((i+1)); done; MP=mp$i
fi
OPTS="$HOST_DIR,mp=/mnt/$NAME,backup=0"; [ "$RO" = ro ] && OPTS="$OPTS,ro=1"
pct set "$CTID" "-$MP" "$OPTS"

echo "Done. Restart the container to activate: pct reboot $CTID"
