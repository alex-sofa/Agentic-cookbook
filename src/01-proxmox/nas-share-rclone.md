# Mounting a NAS share in a privileged LXC with rclone

**Problem:** A privileged LXC cannot run `mount -t cifs`. The container's seccomp filter blocks `mount()` even for root, and the kernel modules are not visible inside the container, so `mount.cifs` fails when installed.

**Solution:** Mount the share in userspace with rclone over FUSE. rclone speaks SMB itself; only the FUSE handshake reaches the kernel, which seccomp permits. A systemd user service starts the mount at boot.

## Steps

1. Pass FUSE into the container (host):
   ```
   pct set <CTID> -features fuse=1
   ```
   Check inside the container: `ls -l /dev/fuse`.

2. Install rclone and create the remote (container, as the service user):
   ```
   rclone config        # new remote "nas", type smb, host <NAS-host>, user <user>
   chmod 600 ~/.config/rclone/rclone.conf
   ```

3. Create `~/.config/systemd/user/rclone-nas.service`:
   ```ini
   [Unit]
   Description=rclone mount of NAS share
   After=network-online.target

   [Service]
   ExecStartPre=/bin/mkdir -p %h/nas
   ExecStart=%h/.local/bin/rclone mount nas:<share> %h/nas --dir-cache-time 30s --vfs-cache-mode writes
   ExecStop=/bin/fusermount -u %h/nas
   Restart=on-failure
   RestartSec=5

   [Install]
   WantedBy=default.target
   ```

4. Enable it and keep it running without a login session:
   ```
   systemctl --user daemon-reload
   systemctl --user enable --now rclone-nas.service
   loginctl enable-linger <user>
   ```

5. Verify:
   ```
   mount | grep rclone      # nas:<share> on /home/<user>/nas type fuse.rclone
   touch ~/nas/t && rm ~/nas/t
   ```

## Notes

- `--vfs-cache-mode writes` streams reads directly and buffers only writes locally. The cache stays small (`~/.cache/rclone`).
- rclone obscures the password in `rclone.conf`. Obscured is not encrypted; keep the file at mode 600.
- The mount is per user. Other users and services in the container see it only with `--allow-other` (needs `user_allow_other` in `/etc/fuse.conf`).
- Mount one share per service instance. Each additional share needs its own remote path and unit.
- FUSE is slower than a kernel mount and has no kernel-level caching. For heavy throughput use a VM or an unprivileged LXC with a [host mount](nas-share.md).
- Alternative on the same principle: `sshfs` or `rclone` against NFS-less NAS protocols (SFTP, WebDAV).

## References

- [rclone mount](https://rclone.org/commands/rclone_mount/)
- [rclone SMB backend](https://rclone.org/smb/)
- [Proxmox: container features](https://pve.proxmox.com/wiki/Linux_Container#pct_options)
