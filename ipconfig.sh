#!/bin/bash
# Windows-style ipconfig for Linux.

VERSION="2.0.0"

RED='\033[0;31m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
NC='\033[0m'

usage() {
    cat <<'EOF'
Usage: ipconfig.sh [options] [interface]

Display:
  -a, --all              Detailed view (DNS servers, DHCP lease, MTU, Wi-Fi, link speed, traffic)
  -H, --hidden           Also show loopback and virtual interfaces (docker, veth, bridges...)
  -q, --quiet            Do not print the banner
      --json             Print the configuration as JSON

Actions:
      --renew [iface]    Renew the DHCP lease (all Ethernet/Wi-Fi interfaces if none given)
      --release [iface]  Release the DHCP lease (disconnects the interface)
      --flushdns         Flush the DNS resolver cache
      --check            Test gateway, DNS and Internet connectivity
      --public           Show the public IP address (queries api.ipify.org)

  -h, --help             Show this help
  -v, --version          Show the version
EOF
}

banner() {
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
}

have() { command -v "$1" >/dev/null 2>&1; }

cidr2mask() {
    local bits=$1 mask=0 i
    (( bits > 0 )) && mask=$(( (0xFFFFFFFF << (32 - bits)) & 0xFFFFFFFF ))
    printf '%d.%d.%d.%d' $(( mask >> 24 & 255 )) $(( mask >> 16 & 255 )) $(( mask >> 8 & 255 )) $(( mask & 255 ))
}

human() {
    local n=$1 units=(B KB MB GB TB PB) i=0 frac=0
    while (( n >= 1024 && i < 5 )); do
        frac=$(( (n % 1024) * 10 / 1024 )); n=$(( n / 1024 )); ((i++))
    done
    (( i == 0 )) && printf '%d B' "$n" || printf '%d.%d %s' "$n" "$frac" "${units[i]}"
}

json_str() {
    local s=$1
    s=${s//\\/\\\\}; s=${s//\"/\\\"}; s=${s//$'\t'/\\t}; s=${s//$'\n'/\\n}; s=${s//$'\r'/}
    printf '"%s"' "$s"
}

json_arr() {
    local out="" v
    for v in "$@"; do out+="${out:+,}$(json_str "$v")"; done
    printf '[%s]' "$out"
}

# Prints "   Label. . . . . . : value" aligned like Windows ipconfig
field() {
    local label=$1 value=$2 color=$3 dots=". . . . . . . . . . . . . . . . . ."
    local n=$(( 33 - ${#label} ))
    (( n < 1 )) && n=1
    echo -e "   ${label}${dots: -n} : ${color}${value}${color:+$NC}"
}

read_sys() { local v; read -r v < "/sys/class/net/$1/$2" 2>/dev/null && printf '%s' "$v"; }

# ---- Data collection: a fixed number of commands, whatever the number of interfaces ----

declare -A NM ADDR4 ADDR6 GW4 GW6 WIFI FLAGS
DEVICES=()

collect() {
    local line idx dev rest fam addr key val

    while read -r idx dev rest; do
        dev=${dev%:}; dev=${dev%@*}
        DEVICES+=("$dev")
        FLAGS[$dev]=${rest%%>*}
    done < <(ip -o link show)

    while read -r idx dev fam addr rest; do
        dev=${dev%@*}
        case $fam in
            inet)  ADDR4[$dev]+="$addr "
                   ;;
            inet6) if [[ $rest == *"scope link"* ]]; then ADDR6[$dev]+="link:$addr "
                   elif [[ $rest == *temporary* ]]; then ADDR6[$dev]+="temp:$addr "
                   elif [[ $rest == *"scope global"* || $rest == *"scope host"* ]]; then ADDR6[$dev]+="global:$addr "
                   fi ;;
        esac
    done < <(ip -o addr show)

    while read -r line; do
        [[ $line =~ via\ ([^ ]+)\ dev\ ([^ ]+) ]] && GW4[${BASH_REMATCH[2]}]+="${BASH_REMATCH[1]} "
    done < <(ip -4 route show default)
    while read -r line; do
        [[ $line =~ via\ ([^ ]+)\ dev\ ([^ ]+) ]] && GW6[${BASH_REMATCH[2]}]+="${BASH_REMATCH[1]} "
    done < <(ip -6 route show default)

    have nmcli || return
    dev=""
    while IFS= read -r line; do
        key=${line%%:*}; val=${line#*:}
        [[ $key == GENERAL.DEVICE ]] && dev=$val
        [[ -n $dev && -n $key ]] || continue
        case $key in
            IP4.DNS*|IP6.DNS*|IP4.DOMAIN*|IP6.DOMAIN*) NM[$dev|${key%%\[*}]+="$val " ;;
            DHCP4.OPTION*) NM[$dev|dhcp_${val%% = *}]=${val#* = } ;;
            *) NM[$dev|$key]=$val ;;
        esac
    done < <(LC_ALL=C nmcli -t -e no -f GENERAL.DEVICE,GENERAL.TYPE,GENERAL.CONNECTION,IP4.DNS,IP4.DOMAIN,IP6.DNS,IP6.DOMAIN,DHCP4.OPTION device show 2>/dev/null)

    # Wi-Fi details only in detailed views, and from NetworkManager's cache (no rescan)
    if (( ALL || JSON )); then
        local inuse signal freq rate ssid
        while IFS=: read -r inuse dev signal freq rate ssid; do
            [[ $inuse == '*' ]] && WIFI[$dev]="$signal|${freq% MHz}|$rate|$ssid"
        done < <(LC_ALL=C nmcli -t -e no -f IN-USE,DEVICE,SIGNAL,FREQ,RATE,SSID device wifi list --rescan no 2>/dev/null)
    fi
}

adapter_type() {
    local dev=$1 t
    read -r t < "/sys/class/net/$dev/type" 2>/dev/null
    if [[ $t == 772 ]]; then echo "Loopback"
    elif [[ -d /sys/class/net/$dev/wireless || -e /sys/class/net/$dev/phy80211 ]]; then echo "Wireless LAN"
    elif [[ $t == 65534 || -e /sys/class/net/$dev/tun_flags || ${NM[$dev|GENERAL.TYPE]} =~ ^(tun|wireguard|vpn)$ ]]; then echo "Tunnel"
    elif [[ -e /sys/devices/virtual/net/$dev ]]; then echo "Virtual"
    else echo "Ethernet"
    fi
}

band() {
    local f=$1
    (( f >= 5925 )) && echo "6 GHz" && return
    (( f >= 4900 )) && echo "5 GHz" && return
    echo "2.4 GHz"
}

# Fills the D_* variables for one interface
describe() {
    local dev=$1 a s
    D_TYPE=$(adapter_type "$dev")
    D_CONN=${NM[$dev|GENERAL.CONNECTION]}
    [[ $D_CONN == "$dev" && $D_TYPE != Wireless* ]] && D_CONN=""
    [[ ,${FLAGS[$dev]}, == *,LOWER_UP,* ]] && D_UP=1 || D_UP=0
    D_MAC=$(read_sys "$dev" address); D_MAC=${D_MAC^^}
    D_MTU=$(read_sys "$dev" mtu)
    D_SUFFIX=${NM[$dev|IP4.DOMAIN]%% *}
    [[ -z $D_SUFFIX ]] && D_SUFFIX=${NM[$dev|IP6.DOMAIN]%% *}
    if [[ -z $D_SUFFIX && $D_TYPE != Loopback ]] && ! have nmcli; then
        D_SUFFIX=$(awk '/^(search|domain)/ {print $2; exit}' /etc/resolv.conf 2>/dev/null)
    fi

    D_V4=(); D_MASK=(); D_V6=(); D_V6TMP=(); D_V6LL=()
    for a in ${ADDR4[$dev]}; do D_V4+=("${a%/*}"); D_MASK+=("$(cidr2mask "${a#*/}")"); done
    for a in ${ADDR6[$dev]}; do
        case $a in
            global:*) D_V6+=("${a#global:}") ;;
            temp:*)   D_V6TMP+=("${a#temp:}") ;;
            link:*)   D_V6LL+=("${a#link:}") ;;
        esac
    done
    D_GW=(${GW6[$dev]} ${GW4[$dev]})
    D_DNS=(${NM[$dev|IP6.DNS]} ${NM[$dev|IP4.DNS]})

    D_DHCP_SERVER=${NM[$dev|dhcp_dhcp_server_identifier]}
    D_LEASE_OBTAINED=""; D_LEASE_EXPIRES=""
    s=${NM[$dev|dhcp_expiry]}
    if [[ -n $s ]]; then
        D_LEASE_EXPIRES=$s
        D_LEASE_OBTAINED=$(( s - ${NM[$dev|dhcp_dhcp_lease_time]:-0} ))
    fi

    D_SPEED=""; D_DUPLEX=""
    if [[ $D_TYPE == Ethernet && $D_UP == 1 ]]; then
        D_SPEED=$(read_sys "$dev" speed); D_DUPLEX=$(read_sys "$dev" duplex)
        (( ${D_SPEED:-0} > 0 )) || { D_SPEED=""; D_DUPLEX=""; }
    fi
    D_RX=$(read_sys "$dev" statistics/rx_bytes); D_TX=$(read_sys "$dev" statistics/tx_bytes)
    IFS='|' read -r D_SIGNAL D_FREQ D_RATE D_SSID <<< "${WIFI[$dev]}"
}

fmt_date() { printf '%(%c)T' "$1"; }

print_text() {
    local dev=$1 i
    echo ""
    if [[ -n $D_CONN ]]; then
        echo -e "$D_TYPE adapter ${GREEN}$dev${NC} (${BLUE}$D_CONN${NC}):"
    else
        echo -e "$D_TYPE adapter ${GREEN}$dev${NC}:"
    fi

    if [[ $D_UP == 0 ]]; then
        field "Media State" "Media disconnected"
        (( ALL )) && [[ -n $D_MAC ]] && field "Physical Address (MAC)" "$D_MAC" "$GREEN"
        return
    fi

    field "Connection-specific DNS Suffix" "$D_SUFFIX"
    [[ -n $D_MAC && $D_MAC != 00:00:00:00:00:00 ]] && field "Physical Address (MAC)" "$D_MAC" "$GREEN"
    if (( ALL )); then
        if have nmcli; then
            [[ -n $D_DHCP_SERVER ]] && field "DHCP Enabled" "Yes" || field "DHCP Enabled" "No"
        fi
        field "MTU" "$D_MTU"
    fi
    for i in "${D_V6[@]}";    do field "IPv6 Address" "$i"; done
    for i in "${D_V6TMP[@]}"; do field "Temporary IPv6 Address" "$i"; done
    for i in "${D_V6LL[@]}";  do field "Link-local IPv6 Address" "$i"; done
    for i in "${!D_V4[@]}"; do
        field "IPv4 Address" "${D_V4[i]}" "$GREEN"
        field "Subnet Mask" "${D_MASK[i]}"
    done
    if (( ALL )); then
        [[ -n $D_LEASE_OBTAINED ]] && field "Lease Obtained" "$(fmt_date "$D_LEASE_OBTAINED")"
        [[ -n $D_LEASE_EXPIRES ]]  && field "Lease Expires" "$(fmt_date "$D_LEASE_EXPIRES")"
    fi
    for i in "${D_GW[@]}"; do field "Default Gateway" "$i" "$RED"; done
    if (( ALL )); then
        [[ -n $D_DHCP_SERVER ]] && field "DHCP Server" "$D_DHCP_SERVER"
        for i in "${!D_DNS[@]}"; do
            (( i == 0 )) && field "DNS Servers" "${D_DNS[i]}" || echo "                                       ${D_DNS[i]}"
        done
        if [[ -n $D_SSID ]]; then
            field "SSID" "$D_SSID" "$BLUE"
            field "Signal" "${D_SIGNAL}%"
            field "Band" "$(band "$D_FREQ") (${D_FREQ} MHz)"
            field "Link Speed" "$D_RATE"
        fi
        [[ -n $D_SPEED ]] && field "Link Speed" "$D_SPEED Mb/s${D_DUPLEX:+ ($D_DUPLEX duplex)}"
        [[ -n $D_RX ]] && field "Received / Sent" "$(human "$D_RX") / $(human "$D_TX")"
    fi
}

print_json() {
    local dev=$1
    printf '{"name":%s,"type":%s,"connection":%s,"connected":%s,"mac":%s,"mtu":%s,' \
        "$(json_str "$dev")" "$(json_str "$D_TYPE")" "$(json_str "$D_CONN")" \
        "$( (( D_UP )) && echo true || echo false )" "$(json_str "$D_MAC")" "${D_MTU:-null}"
    printf '"dns_suffix":%s,"ipv4":%s,"subnet_masks":%s,"ipv6":%s,"ipv6_temporary":%s,"ipv6_link_local":%s,' \
        "$(json_str "$D_SUFFIX")" "$(json_arr "${D_V4[@]}")" "$(json_arr "${D_MASK[@]}")" \
        "$(json_arr "${D_V6[@]}")" "$(json_arr "${D_V6TMP[@]}")" "$(json_arr "${D_V6LL[@]}")"
    printf '"gateways":%s,"dns_servers":%s,"dhcp_server":%s,"lease_obtained":%s,"lease_expires":%s,' \
        "$(json_arr "${D_GW[@]}")" "$(json_arr "${D_DNS[@]}")" "$(json_str "$D_DHCP_SERVER")" \
        "${D_LEASE_OBTAINED:-null}" "${D_LEASE_EXPIRES:-null}"
    printf '"ssid":%s,"signal":%s,"frequency_mhz":%s,"link_speed":%s,"rx_bytes":%s,"tx_bytes":%s}' \
        "$(json_str "$D_SSID")" "${D_SIGNAL:-null}" "${D_FREQ:-null}" \
        "$(json_str "${D_RATE:-${D_SPEED:+$D_SPEED Mb/s}}")" "${D_RX:-null}" "${D_TX:-null}"
}

show() {
    local dev first=1 shown=0
    collect
    if [[ -n $IFACE && ! -e /sys/class/net/$IFACE ]]; then
        echo "ipconfig: interface '$IFACE' not found" >&2; exit 1
    fi
    (( JSON )) && printf '['
    (( JSON || QUIET )) || banner
    for dev in "${DEVICES[@]}"; do
        [[ -n $IFACE && $dev != "$IFACE" ]] && continue
        [[ $dev == p2p-dev-* ]] && continue
        describe "$dev"
        if [[ -z $IFACE ]] && (( ! HIDDEN )) && [[ $D_TYPE == Loopback || $D_TYPE == Virtual ]]; then
            continue
        fi
        if (( JSON )); then
            (( first )) || printf ','
            print_json "$dev"; first=0
        else
            print_text "$dev"
        fi
        shown=1
    done
    if (( JSON )); then echo ']'; return; fi
    (( shown )) || echo -e "\nNo interface to show (use -H to include loopback and virtual interfaces)."
    echo ""
    echo -e "${BLUE}------------------------------------------------------${NC}"
}

# ---- Actions ----

need_nmcli() { have nmcli || { echo "ipconfig: this action needs NetworkManager (nmcli)" >&2; exit 1; }; }

lease_devices() {
    if [[ -n $IFACE ]]; then echo "$IFACE"; return; fi
    LC_ALL=C nmcli -t -f DEVICE,TYPE,STATE device status | awk -F: '($2=="ethernet"||$2=="wifi") && $3=="connected" {print $1}'
}

renew() {
    need_nmcli
    local dev ok=0
    for dev in $(lease_devices); do
        echo "Renewing $dev..."
        nmcli device connect "$dev" >/dev/null && ok=1 || echo "ipconfig: failed to renew $dev" >&2
    done
    (( ok )) || { echo "ipconfig: nothing renewed" >&2; exit 1; }
}

release() {
    need_nmcli
    local dev ok=0
    for dev in $(lease_devices); do
        echo "Releasing $dev..."
        nmcli device disconnect "$dev" >/dev/null && ok=1 || echo "ipconfig: failed to release $dev" >&2
    done
    (( ok )) || { echo "ipconfig: nothing released" >&2; exit 1; }
}

flushdns() {
    if have resolvectl && resolvectl flush-caches 2>/dev/null; then
        echo "Successfully flushed the DNS Resolver Cache."
    elif have resolvectl; then
        echo "ipconfig: flush failed, try: sudo resolvectl flush-caches" >&2; exit 1
    else
        echo "ipconfig: no supported DNS cache found (systemd-resolved)" >&2; exit 1
    fi
}

check() {
    local gw fail=0
    step() { if eval "$2" >/dev/null 2>&1; then echo -e "  ${GREEN}OK${NC}    $1"; else echo -e "  ${RED}FAIL${NC}  $1"; fail=1; fi; }
    gw=$(ip -4 route show default | awk '{print $3; exit}')
    echo "Connectivity check:"
    if [[ -n $gw ]]; then step "Gateway reachable ($gw)" "ping -c1 -W2 $gw"
    else echo -e "  ${RED}FAIL${NC}  No default gateway"; fail=1; fi
    step "DNS resolution (example.com)" "getent hosts example.com"
    step "Internet access (1.1.1.1)" "ping -c1 -W2 1.1.1.1"
    return $fail
}

public_ip() {
    local get ip4 ip6
    if have curl; then get="curl -fsS -m 5"; elif have wget; then get="wget -qO- -T 5"; else
        echo "ipconfig: curl or wget is required" >&2; exit 1; fi
    ip4=$($get https://api.ipify.org 2>/dev/null)
    ip6=$($get https://api6.ipify.org 2>/dev/null)
    [[ -z $ip4 && -z $ip6 ]] && { echo "ipconfig: could not get the public IP" >&2; exit 1; }
    [[ -n $ip4 ]] && field "Public IPv4 Address" "$ip4" "$GREEN"
    [[ -n $ip6 && $ip6 != "$ip4" ]] && field "Public IPv6 Address" "$ip6" "$GREEN"
}

main() {
    ALL=0 HIDDEN=0 QUIET=0 JSON=0 ACTION=show IFACE=""
    while (( $# )); do
        case $1 in
            -a|--all)     ALL=1 ;;
            -H|--hidden)  HIDDEN=1 ;;
            -q|--quiet)   QUIET=1 ;;
            --json)       JSON=1 ;;
            --renew)      ACTION=renew ;;
            --release)    ACTION=release ;;
            --flushdns)   ACTION=flushdns ;;
            --check)      ACTION=check ;;
            --public)     ACTION=public_ip ;;
            -h|--help)    usage; exit 0 ;;
            -v|--version) echo "ipconfig.sh $VERSION"; exit 0 ;;
            -*)           echo "ipconfig: unknown option '$1'" >&2; usage >&2; exit 2 ;;
            *)            IFACE=$1 ;;
        esac
        shift
    done
    have ip || { echo "ipconfig: the 'ip' command (iproute2) is required" >&2; exit 1; }
    $ACTION
}

[[ ${BASH_SOURCE[0]} == "$0" ]] && main "$@"
