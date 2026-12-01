# ipconfig-linux

A small Bash script that prints your Linux network configuration in the familiar Windows `ipconfig` layout.
It shows addresses, masks, gateways and adapter types, and `--all` adds DNS servers, DHCP lease, Wi-Fi signal, link speed and traffic.
It also covers the `ipconfig` actions: renew/release, flush DNS, plus a connectivity check and JSON output.

![Demo](screenshots/demo.png)

## Installation

Requirements: Bash 4.2+, `iproute2` (`ip`). Optional: NetworkManager (`nmcli`) for connection name, DNS, DHCP, Wi-Fi and renew/release; `systemd-resolved` for `--flushdns`; `curl` or `wget` for `--public`.

```bash
git clone https://github.com/the-BOST/ipconfig-linux.git
cd ipconfig-linux
chmod +x ipconfig.sh
./ipconfig.sh

# optional: install system-wide
sudo cp ipconfig.sh /usr/local/bin/ipconfig
```

## Commands

| Command | Description |
|---|---|
| `ipconfig.sh` | Show physical and VPN interfaces |
| `ipconfig.sh <iface>` | Show a single interface |
| `-a`, `--all` | Detailed view: DHCP, lease, DNS servers, MTU, Wi-Fi, link speed, traffic |
| `-H`, `--hidden` | Also show loopback and virtual interfaces (docker, veth, bridges) |
| `-q`, `--quiet` | Hide the banner |
| `--json` | JSON output |
| `--renew [iface]` | Renew the DHCP lease |
| `--release [iface]` | Release the DHCP lease (disconnects the interface) |
| `--flushdns` | Flush the DNS cache |
| `--check` | Test gateway, DNS and Internet connectivity |
| `--public` | Show the public IP (queries api.ipify.org) |
| `-h`, `-v` | Help, version |

![Detailed view](screenshots/all.png)

Run the tests with `tests/test.sh`.

## Compatibility

| OS / Device | Version | Supported |
|---|---|---|
| Fedora | 38+ | ✅ |
| Debian / Ubuntu | Debian 12+, Ubuntu 22.04+ | ✅ |
| Other Linux distros with NetworkManager | any recent | ✅ |
| Linux without NetworkManager | any | ⚠️ no DNS/DHCP/Wi-Fi details, no renew/release |
| WSL | 2 | ⚠️ untested |
| macOS | any | ❌ |
| Windows | any | ❌ (use the native `ipconfig`) |

## License

MIT, see [LICENSE](LICENSE).
