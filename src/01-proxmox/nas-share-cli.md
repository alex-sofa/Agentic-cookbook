# Quick SMB mount, speed test and copy on the CLI

**Problem:** You need a NAS share on a Linux machine for a one-off copy, and a quick check of the transfer speed.

**Solution:** Mount the share by hand, measure with `dd`, copy with `rsync`, unmount. Nothing is written to `fstab`. For a permanent mount, see [Mounting a NAS share](nas-share.md).

## Steps

1. Install the tools and create the mount point:
   ```bash
   sudo apt install -y cifs-utils && sudo mkdir -p /mnt/smb
   ```

2. Mount the share (prompts for the password):
   ```bash
   sudo mount -t cifs //nas.fritz.box/ai /mnt/smb -o username=alex,uid=$(id -u),gid=$(id -g),vers=3.0
   ```

3. Measure the write speed (writes 400 MB, then deletes the file):
   ```bash
   dd if=/dev/zero of=/mnt/smb/speedtest bs=4M count=100 oflag=direct status=progress; rm /mnt/smb/speedtest
   ```

4. Copy the files:
   ```bash
   rsync -ah --progress models/ /mnt/smb/
   ```

5. Unmount when done:
   ```bash
   sudo umount /mnt/smb
   ```

## Notes

- `uid=$(id -u),gid=$(id -g)` makes the files belong to your user, so no `sudo` is needed for the copy.
- A trailing slash on `models/` copies the contents of the folder. Without it, `rsync` creates `/mnt/smb/models/`.
- Read speed: `dd if=/mnt/smb/<large-file> of=/dev/null bs=4M iflag=direct status=progress`.
- Without a prompt, for scripts: add `credentials=/root/.smbcred` to the options, a file with `username=` and `password=` at mode 600.
- If the mount fails, change `vers=3.0` to `2.1` or `3.1.1`. `mount error(13)` means wrong credentials.
- `rsync` can resume an interrupted copy: run the same command again.
