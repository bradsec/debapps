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

# Exercise the unprivileged menu without asking for credentials or changing packages.
if (( EUID != 0 )); then
    cat > "$tmp/sudo" <<'SUDO'
#!/bin/sh
printf '%s\n' "$*" >> "$HOME/calls"
[ "$3" = update ] && [ "$4" = vlc ] && exit 0
exit 1
SUDO
    chmod +x "$tmp/sudo"
    printf '#!/bin/sh\nexit 0\n' > "$tmp/curl"
    menu=$(printf '10\n1\n1\n\nq\nq\n' | ./debapps.sh 2>&1)
    [[ $menu == *'administrator privileges to install qBittorrent.'*'Networking'* ]]
    ./debapps.sh list >/dev/null
    ./debapps.sh check signal >/dev/null
    ./debapps.sh update all >/dev/null 2>&1
    bash src/state.sh record vlc VLC apt vlc
    if ./debapps.sh update all 2>/dev/null; then exit 1; fi
    bash src/state.sh record gimp GIMP apt gimp
    ./debapps.sh update vlc 2>/dev/null
    for args in 'update all' 'remove vlc'; do
        if ./debapps.sh "${args% *}" "${args#* }" 2>/dev/null; then exit 1; fi
    done
    diff -u - "$tmp/calls" <<CALLS
-- $PWD/debapps.sh install qbittorrent
-- $PWD/debapps.sh update all
-- $PWD/debapps.sh update vlc
-- $PWD/debapps.sh update all
-- $PWD/debapps.sh remove vlc
CALLS
fi
