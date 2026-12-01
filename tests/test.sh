#!/bin/bash
# Unit checks for the pure helpers of ipconfig.sh
source "$(dirname "$0")/../ipconfig.sh"
fail=0
eq() { [[ "$2" == "$3" ]] && echo "ok   $1" || { echo "FAIL $1: got '$2', want '$3'"; fail=1; }; }

eq "mask /24" "$(cidr2mask 24)" "255.255.255.0"
eq "mask /23" "$(cidr2mask 23)" "255.255.254.0"
eq "mask /0"  "$(cidr2mask 0)"  "0.0.0.0"
eq "mask /32" "$(cidr2mask 32)" "255.255.255.255"
eq "mask /12" "$(cidr2mask 12)" "255.240.0.0"
eq "human B"  "$(human 512)" "512 B"
eq "human MB" "$(human 1572864)" "1.5 MB"
eq "json esc" "$(json_str 'a"b\c')" '"a\"b\\c"'
eq "json arr" "$(json_arr x y)" '["x","y"]'
eq "json []"  "$(json_arr)" '[]'
eq "band 2.4" "$(band 2412)" "2.4 GHz"
eq "band 5"   "$(band 5180)" "5 GHz"
eq "band 6"   "$(band 5955)" "6 GHz"
eq "dots"     "$(field 'IPv4 Address' 1.2.3.4)" "   IPv4 Address. . . . . . . . . . . : 1.2.3.4"
exit $fail
