#!/bin/bash

RED='\033[0;31m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${BLUE}"
cat <<'EOF'
  ___ ____   ____ ___  _   _ _____ ___ ____
 |_ _|  _ \ / ___/ _ \| \ | |  ___|_ _/ ___|
  | || |_) | |  | | | |  \| | |_   | | |  _
  | ||  __/| |__| |_| | |\  |  _|  | | |_| |
 |___|_|    \____\___/|_| \_|_|   |___\____|
EOF
echo -e "${NC}"
echo -e "${BLUE}======================================================================${NC}"
echo -e "${BLUE}       SYSTEM NETWORK DIAGNOSTIC TOOL  |  LINUX EDITION   ${NC}"
echo -e "${BLUE}======================================================================${NC}"

interfaces=$(ip -o link show up | awk -F': ' '{print $2}')

for dev in $interfaces; do
    echo -e ""

    # Active NetworkManager connection name (SSID or profile) for this device
    net_name=$(nmcli -t -f NAME,DEVICE connection show --active | grep ":$dev" | cut -d: -f1)

    if [ -z "$net_name" ]; then
        echo -e "Ethernet adapter ${GREEN}$dev${NC}:"
    else
        echo -e "Ethernet adapter ${GREEN}$dev${NC} (${BLUE}$net_name${NC}):"
    fi

    dns_suffix=$(grep -m 1 "search" /etc/resolv.conf | awk '{print $2}')
    echo -e "   Connection-specific DNS Suffix  . : ${dns_suffix:-configured}"

    mac=$(cat /sys/class/net/$dev/address 2>/dev/null)
    if [ ! -z "$mac" ]; then
         echo -e "   Physical Address (MAC)  . . . . . : ${GREEN}${mac^^}${NC}"
    fi

    ipv6=$(ip -6 addr show $dev | grep -oP '(?<=inet6 )[\da-f:]+' | head -n 1)
    if [ ! -z "$ipv6" ]; then
        echo -e "   IPv6 Address. . . . . . . . . . . : $ipv6"
    fi

    ipv4=$(ip -4 addr show $dev | grep -oP '(?<=inet )[\d\.]+')
    if [ ! -z "$ipv4" ]; then
        echo -e "   IPv4 Address. . . . . . . . . . . : ${GREEN}$ipv4${NC}"
    fi

    # Only common prefixes are converted to dotted notation, others are shown as CIDR
    mask_cidr=$(ip -4 addr show $dev | grep -oP '(?<=inet )[\d\./]+' | cut -d/ -f2)
    case $mask_cidr in
        24) subnet="255.255.255.0" ;;
        16) subnet="255.255.0.0" ;;
        8)  subnet="255.0.0.0" ;;
        "") subnet="" ;;
        *)  subnet="CIDR /$mask_cidr" ;;
    esac
    if [ ! -z "$subnet" ]; then
        echo -e "   Subnet Mask . . . . . . . . . . . : $subnet"
    fi

    gateway=$(ip route | grep default | grep $dev | awk '{print $3}')
    if [ ! -z "$gateway" ]; then
        echo -e "   Default Gateway . . . . . . . . . : ${RED}$gateway${NC}"
    fi
done

echo ""
echo -e "${BLUE}------------------------------------------------------${NC}"
