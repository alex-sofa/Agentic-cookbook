# Remote sleep and start over Wi-Fi

**Problem:** The AI host should sleep when not needed and start on demand, without an Ethernet cable.

**Solution:** Suspend to RAM (S3) with Wake on Wireless LAN (WoWLAN). A small script on the host enables WoWLAN and suspends; you trigger it over SSH. A magic packet from any machine on the network wakes it.

## Requirements

- The Wi-Fi card supports a magic packet trigger. Check on the host:
  ```bash
  iw phy phy0 info | grep -A12 -i wowlan
  ```
  The output must list `wake up on magic packet`.
- Suspend and resume work (`systemctl suspend`, wake with a keypress). Test this first, especially with an NVIDIA GPU.
- WoWLAN works from suspend (S3), not from a full shutdown: the card must stay connected to the router. After `poweroff` the card normally disconnects.
- SSH key login from the machine that sends the sleep command.
- The Wi-Fi MAC address of the host (`ip link show`), not the Ethernet one.

## Sleep

On the host, `/usr/local/bin/sleep-now.sh`:
```bash
#!/bin/sh
iw phy phy0 wowlan enable magic-packet
systemd-run --on-active=3 systemctl suspend
```
The 3-second delay lets the SSH command return before the connection drops.

Make it root-owned and allow it without a password:
```bash
sudo chown root:root /usr/local/bin/sleep-now.sh
sudo chmod 755 /usr/local/bin/sleep-now.sh
echo 'alex ALL=(root) NOPASSWD: /usr/local/bin/sleep-now.sh' | sudo tee /etc/sudoers.d/sleep-now
sudo chmod 440 /etc/sudoers.d/sleep-now
sudo visudo -c
```

Send the command from any machine (Windows includes an OpenSSH client):
```bash
ssh alex@gamehost sudo /usr/local/bin/sleep-now.sh
```

Nightly suspend at 01:00, using the same script so WoWLAN is set every time:
```bash
echo '0 1 * * * root /usr/local/bin/sleep-now.sh' | sudo tee /etc/cron.d/suspend-nightly
```

## Start

Send a magic packet to the host's Wi-Fi MAC from any machine on the network. `wake.py` runs on Windows, Linux and macOS:
```python
#!/usr/bin/env python3
"""Send a Wake-on-LAN magic packet. Usage: wake.py <MAC> [broadcast-address]"""
import socket
import sys

mac = sys.argv[1].replace(":", "").replace("-", "")
broadcast = sys.argv[2] if len(sys.argv) > 2 else "255.255.255.255"

if len(mac) != 12:
    sys.exit("MAC must have 12 hex digits")

packet = b"\xff" * 6 + bytes.fromhex(mac) * 16

with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
    s.setsockopt(socket.SOL_SOCKET, socket.SO_BROADCAST, 1)
    s.sendto(packet, (broadcast, 9))

print(f"Magic packet sent to {broadcast}")
```
```bash
python wake.py AA:BB:CC:DD:EE:FF
python wake.py AA:BB:CC:DD:EE:FF 192.168.178.255   # explicit subnet broadcast
```
Linux alternative: `apt install wakeonlan`, then `wakeonlan <MAC>`.

## Notes

- The processes, including the tmux session of the [autostart](autostart.md) service, survive suspend. The risk is the NVIDIA GPU context after resume. If the engine fails after wake-up, restart `strata-tmux.service` from a hook in `/usr/lib/systemd/system-sleep/`.
- The phy name (`phy0`) must match your device (`iw dev`).
- With a VPN or several adapters, use the subnet broadcast address as the second argument of `wake.py`.
- If the router does not forward broadcasts to a sleeping client, try sending the packet unicast to the host's IP.
- Docker containers (for example LiteLLM) on a bridge network cannot reach the LAN broadcast; use host networking or send the packet from the host.
- Test the sleep-wake cycle by hand before relying on the cron job.
- Not tested here; the WoWLAN capability output comes from the running host.

## References

- [Wake on Wireless LAN, Linux wireless docs](https://wireless.docs.kernel.org/en/latest/en/users/documentation/wowlan.html)
- [Wake-on-LAN, Arch Wiki](https://wiki.archlinux.org/title/Wol)
