# Proxmox

Recipes for hosting agents on Proxmox VE: choosing VM or LXC, storage, updates and networking.

- [Agent in a VM or an LXC?](vm-vs-lxc.md)
- [Mounting a NAS share](nas-share.md)
- [Mounting a NAS share in a privileged LXC with rclone](nas-share-rclone.md)
- [Quick SMB mount, speed test and copy on the CLI](nas-share-cli.md)
- [Persistent services in an LXC (Ubuntu 25)](persistent-services.md)
- [Updates](updates/README.md)
  - [Keeping host, containers and VMs updated](updates/host-and-os.md)
  - [Updating specific containers](updates/containers.md)
- [Networking](networking/README.md)
  - [Isolating an agent VM without VLANs](networking/isolation-without-vlans.md)
  - [Proxmox host not recognized by the FRITZ!Box](networking/fritzbox-lldp.md)
  - [A transparent Tor gateway on Proxmox](networking/tor-gateway.md)
