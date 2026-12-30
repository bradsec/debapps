#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME=$tmp
unset SUDO_USER
list=$(./debapps.sh list)
[[ $(wc -l <<< "$list") == 29 ]]
[[ $list == *"bitwarden"* && $list == *"sublime"* ]]
if ./debapps.sh update '../bad' 2>/dev/null; then exit 1; fi
if ./debapps.sh remove 2>/dev/null; then exit 1; fi
printf 'q\n' | bash src/noteapps.sh >/dev/null 2>&1
menu=$(printf '3\nq\n8\nq\n9\nq\n10\nq\n14\n' | ./debapps.sh 2>&1)
[[ $menu == *'11. Managed apps (0)'* && $menu == *'14. Quit'* ]]
for name in Thunderbird Audacity Kdenlive "OBS Studio" VLC GIMP Inkscape qBittorrent; do
    [[ $menu == *"$name"* ]]
done
source ./debapps.sh --version >/dev/null
for id in vlc thunderbird gimp obs-studio audacity inkscape kdenlive qbittorrent; do
    [[ ${APP_TYPE[$id]} == apt && ${APP_PACKAGE[$id]} == "$id" ]]
done
for id in joplin standardnotes obsidian; do
    image_entry "$id" > "$tmp/$id.desktop"
    desktop-file-validate "$tmp/$id.desktop"
    [[ -s assets/images/$id-icon.png ]]
done
for _ in 1 2; do
    bash src/state.sh record joplin Joplin appimage joplin
done
[[ $(bash src/state.sh list) == joplin ]]
bash src/state.sh forget joplin
[[ -z $(bash src/state.sh list) ]]
apt-cache() {
    if [[ $* == "policy keepassxc" ]]; then
        echo "Candidate: $candidate"
        return
    fi
    if [[ $* == "madison cursor" && -s $tmp/apt ]]; then
        echo "cursor | 10 | https://downloads.cursor.com/aptrepo stable/main amd64 Packages"
        return
    fi
    echo "google-chrome-stable | 10 | https://dl.google.com/linux/chrome-stable/deb stable/main amd64 Packages"
}
vendor_apt_available chrome
if vendor_apt_available cursor; then exit 1; fi

# Exercise actions below the root and /run lock checks with isolated state.
set +u
apt-get() {
    if [[ $1 == -s ]]; then
        printf 'Remv unrelated [1]\nRemv libreoffice-help-en-us [1]\n'
        if [[ $# == 3 ]]; then printf 'Remv %s [1]\nRemv %s [1]\n' "$3" "$component"; fi
        return
    fi
    echo "$*" >> "$tmp/apt"
    [[ $1 != "$fail_action" ]]
}
candidate=1
main check keepassxc >/dev/null
candidate='(none)'
if main check keepassxc >/dev/null 2>&1; then exit 1; fi
if (batch() { exit 0; }; main update keepassxc) 2>"$tmp/error"; then exit 1; fi
grep -q 'Unmanaged app' "$tmp/error"
[[ ! -e $tmp/apt && -z $(state list) ]]

fail_action=install
if apply_action install keepassxc; then exit 1; fi
[[ -z $(state list) ]]
fail_action=''
for action in install update; do
    : > "$tmp/apt"
    apply_action "$action" keepassxc
    [[ $(<"$tmp/apt") == $'update\ninstall -y keepassxc' ]]
    [[ $(state list) == keepassxc ]]
done
component=keepassxc-full
fail_action=remove
if apply_action remove keepassxc; then exit 1; fi
[[ $(state list) == keepassxc ]]
fail_action=''
: > "$tmp/apt"
apply_action remove keepassxc
[[ $(<"$tmp/apt") == 'remove -y keepassxc keepassxc-full' && -z $(state list) ]]
component=vlc-bin
: > "$tmp/apt"
remove_app vlc
[[ $(<"$tmp/apt") == "remove -y vlc vlc-bin" ]]
for component in obs-plugins vlc vlc-bin; do
    : > "$tmp/apt"
    remove_app obs-studio
    [[ $(<"$tmp/apt") == "remove -y obs-studio $component" ]]
done
component=libreoffice-writer
: > "$tmp/apt"
remove_app libreoffice
[[ $(<"$tmp/apt") == 'remove -y libreoffice libreoffice-writer' ]]

# The deb postinst can create a source that APT has not indexed yet.
resolve_app_download_url() { return 1; }
: > "$tmp/apt"
install_app cursor update
[[ $(<"$tmp/apt") == $'update\ninstall -y cursor' ]]
