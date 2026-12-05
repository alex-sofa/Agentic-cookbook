# Autostart: running the engine in a tmux session at boot

**Problem:** The inference engine (STRATA/BASALT) must start at boot and stay reachable for inspection, without a login.

**Solution:** A systemd service starts a detached tmux session named `strata`. It runs a small glue script, which in turn runs the script with the actual commands. Attach with `tmux attach -t strata` at any time.

## Files

| File | Purpose |
|---|---|
| `/etc/systemd/system/strata-tmux.service` | Starts and stops the session at boot |
| `/home/alex/autostart.sh` | Glue: creates the tmux session if it does not exist |
| `/home/alex/autostart_content.sh` | The commands that run inside the session |

### `strata-tmux.service`

```ini
[Unit]
Description=Autostart STRATA/BASALT in tmux session strata
Wants=network-online.target
After=network-online.target

[Service]
Type=forking
User=alex
WorkingDirectory=/home/alex/
ExecStart=/home/alex/autostart.sh
ExecStop=/usr/bin/tmux kill-session -t strata
KillMode=none
LimitMEMLOCK=infinity

[Install]
WantedBy=multi-user.target
```

- `Type=forking`: the glue script returns after starting the detached session.
- `ExecStop` kills the session, which stops everything running inside it.
- `KillMode=none`: systemd does not kill the processes itself; `ExecStop` does it.
- `LimitMEMLOCK=infinity`: lifts the limit on locked memory for the processes.

### `autostart.sh` (glue)

```bash
#!/usr/bin/env bash
SESSION=strata
cd /home/alex/Strata || exit 1
tmux has-session -t "$SESSION" 2>/dev/null && exit 0
tmux new-session -d -s "$SESSION" -c /home/alex/ \
  "bash -lc './autostart_content.sh; echo; echo \"[script ended, exit code \$?]\"; exec bash'"
```

- Exits if the folder is missing, and quietly if the session already exists, so running it twice is safe.
- After the script ends, `exec bash` keeps the window open for inspection.
- The session starts in `/home/alex/` (`-c`), so `./autostart_content.sh` is looked up there, not in `Strata`.

### `autostart_content.sh` (commands)

Put the commands that start the engine here. Keep it in `/home/alex/`:

```bash
#!/usr/bin/env bash
cd /home/alex/Strata || exit 1
# start the engine here
```

## Steps

1. Create the three files above and make the scripts executable:
   ```bash
   chmod +x /home/alex/autostart.sh /home/alex/autostart_content.sh
   ```
2. Install and start the service:
   ```bash
   sudo cp strata-tmux.service /etc/systemd/system/
   sudo systemctl daemon-reload
   sudo systemctl enable --now strata-tmux.service
   ```
3. Check it:
   ```bash
   systemctl status strata-tmux.service
   tmux attach -t strata          # detach with Ctrl-b d
   ```

## Editing

- **Change what runs:** edit `~/autostart_content.sh`, then `sudo systemctl restart strata-tmux.service`. The restart stops the session, which interrupts the running job.
- **Change the unit:** `sudo systemctl edit --full strata-tmux.service`, then `sudo systemctl daemon-reload` and `restart`.
- **Rename the session:** change `SESSION` in `autostart.sh` and `-t strata` in `ExecStop`.
- **Logs and status:** `journalctl -u strata-tmux.service -n 50`, `systemctl is-enabled strata-tmux.service`.
- **Remove from boot:** `sudo systemctl disable --now strata-tmux.service`.

## Notes

- The session runs as `alex`, so use the same user to attach.
- The exit code in the wrapper needs `\$?` inside the double quotes. Unescaped, the shell that starts tmux expands `$?` first and the message always shows 0.
- Not tested here; the unit and the glue script come from the running setup.

## References

- [systemd.service](https://www.freedesktop.org/software/systemd/man/latest/systemd.service.html)
- [tmux manual](https://man.openbsd.org/tmux)
