# Gaming Linux: start X and Steam over SSH for streaming

**Problem:** A Linux gaming PC is headless or idle, and you want to start Steam remotely (for example for Steam Remote Play or Link) without sitting at the machine.

**Solution:** Start the display manager over SSH, then launch Steam inside the running X session with the session's environment variables set.

## Steps

1. Start X (once per boot):

   ```bash
   sudo systemctl start lightdm
   ```

2. Start Steam in the X session:

   ```bash
   export DISPLAY=:0
   export XAUTHORITY=$HOME/.Xauthority
   export DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/$(id -u)/bus
   nohup steam >/tmp/steam.log 2>&1 &
   ```

3. Check that it runs:

   ```bash
   pgrep -a steam
   tail -f /tmp/steam.log
   ```

## Notes

- Run step 2 as the user who is logged in to the X session, not as root. `DISPLAY=:0` and `XAUTHORITY` point the command at that session.
- LightDM must log that user in automatically (autologin), otherwise X shows only the login screen and Steam has no session. Set `autologin-user=<name>` in `/etc/lightdm/lightdm.conf.d/`.
- `nohup` and `&` keep Steam running after the SSH session closes. The log is in `/tmp/steam.log`.
- To stop Steam: `steam -shutdown`.
- `DBUS_SESSION_BUS_ADDRESS` assumes the user bus at `/run/user/<uid>/bus`, which exists while the user has a session.
