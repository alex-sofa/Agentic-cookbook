# A Transparent Tor Gateway on Proxmox

This chapter routes the internet traffic of an LXC container through Tor using a second, dedicated gateway container. The client needs no proxy settings, and it can keep direct access to the local network.

## Architecture

```text
Local network ───── vmbr0 ───────────── Client (eth0, no gateway)
                                          │ eth1, default route
                                        vmbr1 (internal only)
                                          │ eth1
Internet ── Router ── vmbr0 ── (eth0) Tor gateway
```

| Component | Interface | Bridge | Address | Default gateway |
|---|---|---|---|---|
| Proxmox node | `vmbr1` | – | **none** | none |
| Tor gateway | eth0 | `vmbr0` | static, e.g. `192.168.1.10/24` | router, e.g. `192.168.1.1` |
| Tor gateway | eth1 | `vmbr1` | `10.10.10.1/24` | none |
| Client | eth0 | `vmbr0` | static, e.g. `192.168.1.20/24` | **none** |
| Client | eth1 | `vmbr1` | `10.10.10.2/24` | `10.10.10.1` |

Replace the `192.168.1.x` examples with addresses from your own network. Make sure `10.10.10.0/24` and `10.192.0.0/10` are not already in use.

## 1. The bridge

In the Proxmox web interface, open **node → System → Network → Create → Linux Bridge**.

| Field | Value |
|---|---|
| Name | `vmbr1` |
| IPv4/CIDR, Gateway | empty |
| IPv6/CIDR, Gateway | empty |
| Bridge ports | empty |
| Autostart | enabled |

Check the pending changes, which should not touch `vmbr0`, then click **Apply Configuration**.

The resulting entry in `/etc/network/interfaces` on the node looks like this:

```text
auto vmbr1
iface vmbr1 inet manual
        bridge-ports none
        bridge-stp off
        bridge-fd 0
```

> **Common mistake:** giving the node an address on `vmbr1`. If the node holds `10.10.10.1`, the client may talk to the node instead of the gateway. Ping succeeds, but DNS and web traffic fail.

## 2. The Tor gateway

Create a Debian LXC container (a small VM also works) with the two interfaces listed above. Leave the Proxmox **Firewall** box unticked on eth1.

### Install

```bash
apt update && apt install -y tor nftables curl
```

### `/etc/tor/torrc`

```text
# Transparent proxy and DNS for clients on the internal bridge
VirtualAddrNetworkIPv4 10.192.0.0/10
AutomapHostsOnResolve 1
TransPort 10.10.10.1:9040
DNSPort 10.10.10.1:53

# Client only: never relay or exit for others
ClientOnly 1
ExitRelay 0
```

### `/etc/nftables.conf`

```text
#!/usr/sbin/nft -f
flush ruleset

table ip nat {
  chain prerouting {
    type nat hook prerouting priority dstnat;
    iifname "eth1" meta l4proto tcp counter redirect to :9040
  }
}

table inet filter {
  chain forward {
    type filter hook forward priority filter; policy drop;
  }
}
```

In a VM the internal card may have another name, such as `ens19`. Check with `ip -br addr`.

### Activate

```bash
nft -c -f /etc/nftables.conf
systemctl enable nftables tor
systemctl restart nftables tor
```

### Check

```bash
ss -lntup | grep -E ':9040|:53 '
nft list ruleset
journalctl -u tor@default --no-pager | grep -i bootstrapped | tail -n 5
curl --socks5-hostname 127.0.0.1:9050 https://check.torproject.org/api/ip
```

Expected: Tor listens on both ports, reaches `Bootstrapped 100%`, and the last command returns `"IsTor":true`.

If Tor does not start in an LXC container, try enabling **Options → Features → Nesting**.

## 3. The client

Take a snapshot first, and install any test tools while the client still has normal internet access:

```bash
apt update && apt install -y curl
```

### Network

Set both interfaces as in the table above. Set IPv6 to **Static** with empty fields, and leave **Firewall** unticked on eth1.

### DNS

In **container → DNS**, set the DNS server to `10.10.10.1`. Do not rely on editing `/etc/resolv.conf`, as Proxmox manages it.

### Disable IPv6

Without this, router advertisements on eth0 can give the client an IPv6 route that bypasses Tor. Run **inside the client**, not on the Proxmox node:

```bash
printf 'net.ipv6.conf.all.disable_ipv6=1\nnet.ipv6.conf.default.disable_ipv6=1\n' > /etc/sysctl.d/99-no-ipv6.conf
```

Reboot the client.

### Start order

Under **Options → Start/Shutdown order**, give the gateway a lower number than its clients.

## 4. Testing

Run in the client:

| Command | Expected result |
|---|---|
| `ip route` | Only one default route, via `10.10.10.1` on eth1 |
| `cat /etc/resolv.conf` | `nameserver 10.10.10.1` |
| `ip -6 addr` | No output |
| `ip neigh show 10.10.10.1` (after a ping) | MAC address of the gateway's eth1 |
| `curl https://check.torproject.org/api/ip` | `"IsTor":true` |
| `curl -6 --max-time 10 https://ifconfig.co` | Fails |

**Leak test:** shut down the gateway and repeat the Tor check. It must fail. Repeat the checks after rebooting both containers.

## 5. Troubleshooting

| Symptom | Check |
|---|---|
| Ping to `10.10.10.1` works, DNS and web fail | Another device holds `10.10.10.1`, often the node's `vmbr1` |
| Names resolve, connections time out | DNS may still point to the router; check `resolv.conf` and the redirect counter |
| Redirect counter stays at 0 | Both eth1 cards on `vmbr1`, client default route, Proxmox firewall |
| Nothing arrives on the gateway | `tcpdump -eni eth1` on the gateway; `ip -br link show master vmbr1` on the node |
| Counter rises, still no connection | `journalctl -u tor@default -n 40 --no-pager` |
| Ping to internet hosts fails | Expected: this setup carries only TCP and DNS |

## 6. Limitations

- Only TCP and DNS go through Tor. Other UDP traffic and ping do not.
- The client's eth0 still reaches the local network directly, including any proxy or DNS server there. For stricter isolation, give the client only eth1.
- The internet provider can see that Tor is in use.
- Tor does not hide what you tell a website, such as an account login.
- Some services block or challenge Tor connections, and speed is lower.
- Incoming connections from the internet are not provided by this setup.

## Appendix A: Optional SOCKS proxy for the local network

Add to the gateway's `torrc`, using its eth0 address, then restart Tor:

```text
SocksPort 127.0.0.1:9050
SocksPort 192.168.1.10:9050
SocksPolicy accept 192.168.1.0/24
SocksPolicy reject *
```

The proxy has no password. Never forward port 9050 on the router.

## Appendix B: Tor bridges

A **Tor bridge** is unrelated to the Linux bridge `vmbr1`. It is an unlisted entry point into the Tor network. These two examples are not part of the tested setup; consult the Tor Project's current documentation before using them.

Install the transport on the machine concerned:

```bash
apt install -y obfs4proxy
```

### Using a bridge as a client

Useful where Tor is blocked or its use should be less obvious. Add to the gateway's `torrc`, with a bridge line obtained from <https://bridges.torproject.org>:

```text
UseBridges 1
ClientTransportPlugin obfs4 exec /usr/bin/obfs4proxy
Bridge obfs4 <IP>:<PORT> <FINGERPRINT> cert=<CERT> iat-mode=0
```

### Running a bridge for others

This shares your connection with other Tor users as an entry point, not as an exit. Use a **separate container** with normal internet access, not the gateway above.

```text
BridgeRelay 1
ORPort 9001
ServerTransportPlugin obfs4 exec /usr/bin/obfs4proxy
ServerTransportListenAddr obfs4 0.0.0.0:8443
ExtORPort auto
ExitRelay 0
Nickname <name>
ContactInfo <contact address>
```

Do not set `ClientOnly 1` here. Both TCP ports (`9001` and `8443`) must be reachable from the internet, which requires port forwarding on the router.
