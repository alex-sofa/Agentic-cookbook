# Summary

[Introduction](introduction.md)

# Chapters

- [Proxmox](01-proxmox/README.md)
  - [Agent in a VM or an LXC?](01-proxmox/vm-vs-lxc.md)
  - [Mounting a NAS share](01-proxmox/nas-share.md)
  - [Mounting a NAS share in a privileged LXC with rclone](01-proxmox/nas-share-rclone.md)
  - [Quick SMB mount, speed test and copy on the CLI](01-proxmox/nas-share-cli.md)
  - [Persistent services in an LXC (Ubuntu 25)](01-proxmox/persistent-services.md)
  - [Updates](01-proxmox/updates/README.md)
    - [Keeping host, containers and VMs updated](01-proxmox/updates/host-and-os.md)
    - [Updating specific containers](01-proxmox/updates/containers.md)
  - [Networking](01-proxmox/networking/README.md)
    - [Isolating an agent VM without VLANs](01-proxmox/networking/isolation-without-vlans.md)
    - [Proxmox host not recognized by the FRITZ!Box](01-proxmox/networking/fritzbox-lldp.md)
    - [A transparent Tor gateway on Proxmox](01-proxmox/networking/tor-gateway.md)
- [Agents](02-agents/README.md)
  - [Avoiding AI slop](02-agents/avoiding-ai-slop.md)
  - [Personal agent rules](02-agents/personal-rules.md)
- [OpenCode](03-opencode/README.md)
  - [OpenCode permissions for MCP tools](03-opencode/opencode-permissions.md)
  - [OpenCode Code Mode vs. direct MCP tool calls](03-opencode/opencode-code-mode.md)
  - [OpenCode server as a service on a VM or LXC](03-opencode/opencode-server-service.md)
  - [OpenCode: high CPU and RAM, disable snapshots](03-opencode/opencode-high-cpu-ram.md)
- [Windows](04-windows/README.md)
  - [Classic context menu in Windows 11](04-windows/classic-context-menu.md)
  - [SSH keys on Windows (command line)](04-windows/ssh-keys.md)
- [Local LLM](05-local-llm/README.md)
  - [Setting up Basalt on Ubuntu](05-local-llm/basalt-ubuntu.md)
  - [RAM and LLM tuning on AM5](05-local-llm/ram-and-llm-tuning.md)
  - [Autostart: running the engine in a tmux session at boot](05-local-llm/autostart.md)
  - [Remote sleep and start over Wi-Fi](05-local-llm/remote-sleep-start.md)
  - [LiteLLM gateway: install and autostart](05-local-llm/litellm-gateway.md)
- [NAS](06-nas/README.md)
  - [Asustor NAS: HDD hibernation fix](06-nas/asustor-hdd-hibernation.md)
- [Linux](07-linux/README.md)
  - [SSH keys: create, distribute, log in](07-linux/ssh-keys.md)

---

[Recipe template](template.md)
