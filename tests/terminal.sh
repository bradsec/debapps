#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export HOME=$tmp TERM=xterm NO_COLOR=1 LC_ALL=C.UTF-8
unset SUDO_USER
menu=$(printf kq | script -qec 'stty rows 24 cols 90; ./debapps.sh' /dev/null)
menu=${menu//$'\r'/}
[[ $menu == *$'\e[2J\n █'* && $menu == *$'█\n\n debapps '* ]]
[[ $(grep -c '^ █' <<< "$menu") == 10 ]]
[[ $menu == *'14. Quit'* ]]

# Use a real PTY and keep all source checks offline.
printf '#!/bin/sh\nexit 0\n' > "$tmp/curl"
chmod +x "$tmp/curl"
export PATH="$tmp:$PATH"
check=$(script -qec 'stty rows 24 cols 90; ./debapps.sh check signal' /dev/null)
[[ $check == *$'\r\e[2K[1/1] check Signal  https://updates.signal.org/'* ]]
[[ $check == *$'\r\e[2K1 succeeded, 0 failed'* && $check != *$'\n'* ]]
log=$(./debapps.sh check signal)
[[ $log == *'https://updates.signal.org/desktop/apt/dists/xenial/InRelease'* && $log != *$'\e'* ]]
printf '#!/bin/sh\nexit 1\n' > "$tmp/curl"
if failure=$(script -qec 'stty rows 24 cols 40; ./debapps.sh check signal' /dev/null); then exit 1; fi
[[ $failure == *'...'* && $failure == *'FAIL  signal'* && $failure == *'0 succeeded, 1 failed'* ]]
