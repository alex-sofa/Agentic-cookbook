# OpenCode: high CPU and RAM, disable snapshots

**Problem:** The OpenCode CLI or server uses very high CPU (often 100–200 %) and a lot of RAM, even when idle.

**Solution:** Disable snapshots in `opencode.json`. This brings usage back to negligible levels.

## Steps

Global config (`~/.config/opencode/opencode.json`) or per project (`opencode.json` in the project root):

```json
{
  "$schema": "https://opencode.ai/config.json",
  "snapshots": false
}
```

Merge the key into an existing file, then restart OpenCode. For the [server service](opencode-server-service.md):

```bash
systemctl restart opencode-server
```

## Notes

- The key is `snapshots` (plural). A user in the issue reported `snapshot` (singular) had no effect and higher CPU.
- With snapshots off, OpenCode no longer records file states for undo/revert of its edits. Use git for that.
- The issue lists further causes and workarounds: the TUI spinner redrawing the screen (disable animations) and a second file watcher on large trees (`OPENCODE_DISABLE_FFF=1`). Add the variable to `/etc/opencode-server.env` for the service.
- Check the effect with `top -p $(pgrep -f 'opencode')` before and after.

## References

- [OpenCode issue 30086](https://github.com/anomalyco/opencode/issues/30086)
