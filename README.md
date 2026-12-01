# ipconfig-linux

A small Bash script that prints your Linux network configuration in the familiar Windows `ipconfig` layout.
For each active interface it shows the connection name, DNS suffix, MAC, IPv4/IPv6 addresses, subnet mask and default gateway.

![Demo](screenshots/demo.png)

## Installation

Requirements: Bash 4+, `iproute2` (`ip`), GNU `grep` (with `-P`), NetworkManager (`nmcli`, optional: shows the connection name).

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
| `./ipconfig.sh` | Show the configuration of every active network interface |
| `ipconfig` | Same, once installed in `/usr/local/bin` |

## Compatibility

| OS / Device | Version | Supported |
|---|---|---|
| Fedora | 38+ | ✅ |
| Debian / Ubuntu | Debian 12+, Ubuntu 22.04+ | ✅ |
| Other Linux distros with NetworkManager | any recent | ✅ |
| Linux without NetworkManager | any | ⚠️ connection name not shown |
| WSL | 2 | ⚠️ untested |
| macOS | any | ❌ |
| Windows | any | ❌ (use the native `ipconfig`) |

## License

MIT, see [LICENSE](LICENSE).
