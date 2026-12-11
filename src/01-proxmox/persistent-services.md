# Persistent services in an LXC (Ubuntu 25)

**Problem:** A service started by hand, in a shell or in tmux, is gone after a container or host reboot.

**Solution:** Run the service under systemd inside the container, enable it, and let Proxmox start the container at boot. Everything below applies to Ubuntu 25.04/25.10 containers.

## 0. Check existing services

Inside the container:

```bash
systemctl list-units --type=service --state=running      # what runs now
systemctl list-unit-files --type=service --state=enabled # what starts at boot
systemctl --failed                                       # what failed
systemctl status ssh                                     # one service in detail
systemctl cat ssh                                        # its unit file, incl. drop-ins
journalctl -u ssh -b --no-pager | tail -20               # its log since boot
ls /etc/systemd/system/                                  # your own units
```

`enabled` = starts at boot, `active` = running now. A service can be one without the other.

## 1. Start the container with the host

On the Proxmox host (`CTID` = container ID):

```bash
CTID=101
pct set $CTID --onboot 1
pct set $CTID --startup order=2,up=30   # optional: start order, wait 30 s before the next one
pct config $CTID | grep -E 'onboot|startup'
```

Order matters when a container depends on another one (database, NAS, gateway). Lower `order` starts first; `up` is the delay before the next one.

## 2. System service (runs without login)

Inside the container, as root. Replace the user, paths and command:

```bash
sudo tee /etc/systemd/system/myservice.service >/dev/null <<'UNIT'
[Unit]
Description=My service
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
User=alex
WorkingDirectory=/home/alex/myservice
ExecStart=/home/alex/myservice/run.sh
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
UNIT

sudo systemctl daemon-reload
sudo systemctl enable --now myservice
systemctl status myservice
```

- `enable` creates the boot symlink; `--now` also starts it immediately.
- `Restart=on-failure` restarts after crashes. Use `Restart=always` for services that must never stay down.
- Use absolute paths in `ExecStart`. systemd has no shell profile and a minimal `PATH`.
- Environment: `Environment=KEY=value` or `EnvironmentFile=/etc/myservice.env` (`chmod 600`) for secrets.
- Edit later with `sudo systemctl edit --full myservice`, then `sudo systemctl restart myservice`.

## 3. User service (no root, but needs linger)

User units only run while the user is logged in. `linger` starts them at boot:

```bash
sudo loginctl enable-linger alex
```

Then as that user:

```bash
mkdir -p ~/.config/systemd/user
nano ~/.config/systemd/user/myservice.service   # same unit, but WantedBy=default.target and no User=
systemctl --user daemon-reload
systemctl --user enable --now myservice
```

If `systemctl --user` fails with `$XDG_RUNTIME_DIR not defined` after `su` or `pct exec`, log in via SSH or use `sudo machinectl shell alex@`.

## 4. Docker in the container

Docker needs nesting on the Proxmox side (host):

```bash
pct set $CTID --features nesting=1,keyctl=1
pct reboot $CTID
```

Inside the container, enable the daemon and give each container a restart policy:

```bash
sudo systemctl enable docker
```

```yaml
# compose.yaml
services:
  app:
    image: ...
    restart: unless-stopped
```

`unless-stopped` brings the container back after a reboot, but not after a manual `docker stop`. If compose must wait for other mounts or services, wrap it in a oneshot unit as in [LiteLLM gateway](../05-local-llm/litellm-gateway.md).

## 5. Wait for mounts

When the service needs a bind-mounted NAS share, add to `[Unit]`:

```ini
RequiresMountsFor=/mnt/nas
```

The host must have the share mounted before the container starts. See [Mounting a NAS share](nas-share.md) (`x-systemd.automount`, `nofail`).

## 6. Verify the reboot

```bash
pct reboot $CTID                         # container only
# or reboot the whole Proxmox host
pct exec $CTID -- systemctl is-active myservice
pct exec $CTID -- systemctl --failed
pct exec $CTID -- journalctl -u myservice -b --no-pager | tail -30
```

## Example: a new service end to end

A small web server on port 8080 serving `/srv/www`, as a dedicated user. Paste as one block inside the container:

```bash
# 1. Check the name is free and the port is unused
systemctl list-unit-files | grep -i demo-web || echo "name free"
ss -tlnp | grep ':8080' || echo "port free"

# 2. User and content
sudo useradd --system --home /srv/www --shell /usr/sbin/nologin demo
sudo mkdir -p /srv/www && echo hello | sudo tee /srv/www/index.html >/dev/null
sudo chown -R demo: /srv/www

# 3. Unit
sudo tee /etc/systemd/system/demo-web.service >/dev/null <<'UNIT'
[Unit]
Description=Demo web server
After=network-online.target
Wants=network-online.target

[Service]
User=demo
WorkingDirectory=/srv/www
ExecStart=/usr/bin/python3 -m http.server 8080
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
UNIT

# 4. Validate, load, enable, start
systemd-analyze verify /etc/systemd/system/demo-web.service
sudo systemctl daemon-reload
sudo systemctl enable --now demo-web

# 5. Check
systemctl is-enabled demo-web
systemctl is-active demo-web
curl -s localhost:8080
journalctl -u demo-web -n 20 --no-pager
```

Remove it again:

```bash
sudo systemctl disable --now demo-web
sudo rm /etc/systemd/system/demo-web.service
sudo systemctl daemon-reload
```

## Notes

- Ready-made example for OpenCode: [OpenCode server as a service](../03-opencode/opencode-server-service.md).
- Tmux or `nohup` is not persistence. For tmux sessions use a `Type=forking` unit, see [Autostart](../05-local-llm/autostart.md).
- `crontab -e` with `@reboot` works for simple cases, but has no restart, logging or ordering.
- A service that exits immediately after start is `Type=oneshot` with `RemainAfterExit=yes`, not `simple`.
- Unprivileged containers: the service user's UID maps to a different host UID. Files on bind mounts must be accessible through the mapped IDs, see [Mounting a NAS share](nas-share.md).
- Check boot ordering problems with `systemd-analyze critical-chain myservice.service`.

## References

- [systemd.service](https://www.freedesktop.org/software/systemd/man/latest/systemd.service.html)
- [Proxmox pct(1)](https://pve.proxmox.com/pve-docs/pct.1.html)
