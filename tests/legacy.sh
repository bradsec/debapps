#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d /tmp/debapps-test.XXXXXXXX)
trap 'rm -rf -- "$tmp"' EXIT
# Redirect system paths in the installer without exposing a runtime override to sudo.
sed "s|/opt/|$tmp/opt/|g; s|/usr/|$tmp/usr/|g" src/install.sh > "$tmp/install.sh"
# shellcheck disable=SC1091
source "$tmp/install.sh"
# shellcheck disable=SC2034
declare -A APP_NAME=([joplin]=Joplin) APP_TYPE=([joplin]=appimage) APP_PACKAGE=([joplin]=joplin)
# shellcheck disable=SC2034
ROOT=$PWD
apt-get() { return 0; }
app=$tmp/opt/joplin
desktop=$tmp/usr/share/applications
bin=$tmp/usr/local/bin/joplin
mkdir -p "$app" "$desktop" "${bin%/*}"
target=$app/joplin.AppImage
printf '\177ELF' > "$tmp/image"
touch "$target" "$tmp/shared.png" "$app/notes"
printf '%s\n' "$target" "$tmp/shared.png" "$app/notes" > "$app/install.log"
printf 'Exec="%s" %%U\n' "$target" > "$desktop/vendor.desktop"
printf 'Exec="%s.other" %%U\n' "$target" > "$desktop/other.desktop"
ln -s "$target" "$bin"
install_image joplin "$tmp"
[[ ! -e $desktop/vendor.desktop && -f $desktop/joplin.desktop ]]
[[ ! -e $app/install.log && -f $app/notes && -f $tmp/shared.png ]]
printf 'Exec="%s" %%U\n' "$target" > "$desktop/vendor.desktop"
remove_app joplin
[[ ! -e $desktop/vendor.desktop && ! -e $desktop/joplin.desktop && ! -L $bin && ! -e $target ]]
[[ -f $desktop/other.desktop && -f $app/notes && -f $tmp/shared.png ]]
touch "$bin" "$desktop/joplin.desktop"
if install_image joplin "$tmp"; then exit 1; fi
remove_app joplin
[[ -f $bin && -f $desktop/joplin.desktop ]]
echo 'Legacy AppImage tests passed'
