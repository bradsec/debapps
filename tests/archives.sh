#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d /tmp/debapps-test.XXXXXXXX)
trap 'rm -rf -- "$tmp"' EXIT
# Relocate the system paths in a private copy, including the desktop entry.
sed "s|/opt|$tmp/opt|g; s|/usr/|$tmp/usr/|g" src/archives.sh > "$tmp/archives.sh"
# shellcheck disable=SC1091
source "$tmp/archives.sh"
print_message() { echo "$*" >&2; }
resolve_app_download_url() { echo "$tmp/$1.tar"; }
download_file() { cp "$2" "$1"; }
postman_cache() { [[ $cache == ok ]]; }
export HOME=$tmp/home
get_user() { echo desktop; }
stat() { [[ $* == "-c %U $tor" ]] && echo desktop; }
chown() {
    [[ $1 == -R && $2 == desktop: && $3 == "$tmp"/opt/.debapps.*/tor-browser ]] || return 1
    owned=$3
}
runuser() {
    shift 3
    if [[ $1 == cp && $4 != "${owned:-}/." ]]; then return 1; fi
    "$@"
}
dpkg-query() { return 1; }
apt-cache() { echo 'Candidate: 1'; }
apt-get() { echo "$*" >> "$tmp/apt"; }

install_archive tor
[[ $(<"$tmp/apt") == 'install -y torbrowser-launcher' ]]
tor=$tmp/opt/tor-browser
mkdir -p "$tor/Browser/TorBrowser/Data"
printf '#!/bin/sh\nexit 0\n' > "$tor/Browser/start-tor-browser"
chmod 700 "$tor" "$tor/Browser" "$tor/Browser/start-tor-browser"
entry=$HOME/.local/share/applications/start-tor-browser.desktop
mkdir -p "$(dirname "$entry")"
echo "Exec=sh -c '$tor/Browser/start-tor-browser'" > "$entry"
echo default > "$tor/Browser/TorBrowser/Data/profile"
tar -cf "$tmp/tor.tar" -C "$tmp/opt" tor-browser
echo saved > "$tor/Browser/TorBrowser/Data/profile"
: > "$tmp/apt"
install_archive tor
[[ ! -s $tmp/apt && -x $tmp/usr/local/bin/tor-browser ]]
desktop-file-validate "$entry"
grep -Fxq "Exec=$tor/Browser/start-tor-browser" "$entry"
[[ $(<"$tor/Browser/TorBrowser/Data/profile") == saved ]]
remove_archive tor
[[ ! -e $entry && ! -e $tor && ! -L $tmp/usr/local/bin/tor-browser ]]
mkdir "$tor"
echo 'Exec=/some/other/browser' > "$entry"
ln -s /some/other/browser "$tmp/usr/local/bin/tor-browser"
remove_archive tor
[[ -f $entry && -L $tmp/usr/local/bin/tor-browser ]]

mkdir -p "$tmp/Postman/app/resources/app/assets"
echo image > "$tmp/Postman/app/resources/app/assets/icon.png"
echo new > "$tmp/Postman/Postman"
chmod +x "$tmp/Postman/Postman"
tar -cf "$tmp/postman.tar" -C "$tmp" Postman
postman=$tmp/opt/Postman
mkdir "$postman"
touch "$postman/keep"
cache=ok
if install_archive postman 2>"$tmp/error"; then exit 1; fi
if remove_archive postman 2>"$tmp/error"; then exit 1; fi
[[ -f $postman/keep ]]
mv "$postman" "$tmp/backup"
ln -s "$tmp/backup" "$postman"
if install_archive postman 2>"$tmp/error"; then exit 1; fi
unlink "$postman"
install_archive postman
echo old > "$postman/Postman"
cache=fail
if install_archive postman; then exit 1; fi
[[ $(<"$postman/Postman") == old ]]
cache=ok
(
    # shellcheck disable=SC2317 # Called from install_archive in the relocated script.
    mv() {
        if [[ $2 == */Postman && $3 == "$postman" ]]; then
            touch "$tmp/swap-failed"
            return 1
        fi
        command mv "$@"
    }
    if install_archive postman; then exit 1; fi
    [[ -e $tmp/swap-failed && $(<"$postman/Postman") == old ]]
)
install_archive postman
[[ $(<"$postman/Postman") == new ]]
remove_archive postman
[[ ! -e $postman && -f $tmp/backup/keep ]]
bin=$tmp/usr/local/bin/postman
desktop=$tmp/usr/share/applications/postman.desktop
icon=$tmp/usr/share/icons/hicolor/256x256/apps/postman.png
[[ ! -L $bin && ! -e $desktop && ! -e $icon ]]
mkdir -p "$tmp/usr/sbin"
ln -s /other/postman "$tmp/usr/sbin/postman"
for file in "$bin" "$desktop" "$icon"; do
    echo unrelated > "$file"
    if install_archive postman 2>"$tmp/error"; then exit 1; fi
    remove_archive postman
    [[ $(<"$file") == unrelated && -L $tmp/usr/sbin/postman ]]
    unlink "$file"
done
install_archive postman
unlink "$bin"
ln -s /other/postman "$bin"
echo unrelated > "$desktop"
echo replacement > "$icon"
remove_archive postman
[[ $(readlink "$bin") == /other/postman && $(<"$desktop") == unrelated && $(<"$icon") == replacement ]]
