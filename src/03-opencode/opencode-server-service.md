# OpenCode server as a service on a VM or LXC

**Problem:** `opencode serve` runs in a shell and stops at logout or reboot.

**Solution:** Run it as a systemd service as root, with the password in an environment file. Assumes Ubuntu 25 and OpenCode installed for root in `/root/.opencode/bin`.

## Steps

Paste as one block as root on the VM or inside the LXC. Adjust the first three variables.

```bash
OC_DIR=/root/projects             # working directory the server starts in
OC_PORT=4096
OC_PASS=$(openssl rand -base64 24) # server password, printed at the end

# 1. Find the binary (installer default: ~/.opencode/bin/opencode)
OC_BIN=$(command -v opencode || echo /root/.opencode/bin/opencode)
test -x "$OC_BIN" || { echo "opencode not found: $OC_BIN"; exit 1; }
mkdir -p "$OC_DIR"

# 2. Environment file (secrets, readable by root only)
cat > /etc/opencode-server.env <<ENV
OPENCODE_SERVER_USERNAME=opencode
OPENCODE_SERVER_PASSWORD=$OC_PASS
ENV
chmod 600 /etc/opencode-server.env

# 3. Unit
cat > /etc/systemd/system/opencode-server.service <<UNIT
[Unit]
Description=OpenCode server
After=network-online.target
Wants=network-online.target

[Service]
User=root
Environment=HOME=/root
WorkingDirectory=$OC_DIR
EnvironmentFile=/etc/opencode-server.env
ExecStart=$OC_BIN serve --hostname 0.0.0.0 --port $OC_PORT
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
UNIT

# 4. Load, enable, start
systemctl daemon-reload
systemctl enable --now opencode-server

# 5. Check
systemctl is-active opencode-server
journalctl -u opencode-server -n 20 --no-pager
echo "URL:      http://$(hostname -I | cut -d' ' -f1):$OC_PORT"
echo "User:     opencode"
echo "Password: $OC_PASS"
```

Connect from another machine:

```bash
opencode attach http://<host>:4096
```

Manage it:

```bash
systemctl restart opencode-server        # after an OpenCode update or a config change
systemctl edit opencode-server           # override the port or the command
journalctl -fu opencode-server           # follow the log
```

Web UI instead of the headless server: replace `serve` with `web` in `ExecStart`.

## Notes

- The service runs as root and reads `/root/.config/opencode` and the auth data there. Run `opencode auth login` as root first.
- Keep the password in the env file. Without `OPENCODE_SERVER_PASSWORD` the server is open to everyone who reaches the port.
- `--hostname 0.0.0.0` listens on every interface. Use `127.0.0.1` behind a reverse proxy or an SSH tunnel (`ssh -L 4096:localhost:4096 host`), and do not expose the port to the internet.
- Update OpenCode as root (`opencode upgrade`), then restart the service.
- The agent can run commands as root. Run it only in a VM or an unprivileged LXC without access to anything valuable, see [Agent in a VM or an LXC?](../01-proxmox/vm-vs-lxc.md).
- Generic background: [Persistent services in an LXC](../01-proxmox/persistent-services.md). In an LXC, set `pct set <CTID> --onboot 1` on the host.
- The flags and variables above come from my knowledge of OpenCode's server mode and are not verified against your installed version. Check `opencode serve --help`.

## References

- [OpenCode server documentation](https://opencode.ai/docs/server/)
