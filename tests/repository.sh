#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d /tmp/debapps-test.XXXXXXXX)
trap 'rm -rf -- "$tmp"' EXIT
sed "s|/etc/apt/|$tmp/etc/apt/|g; s|/usr/share/keyrings/|$tmp/usr/share/keyrings/|g" \
    src/catalog.sh src/app-manifest.sh src/install.sh > "$tmp/installer.sh"
# shellcheck disable=SC1091
source "$tmp/installer.sh"
apt-get() { [[ $* == 'remove -y code' ]]; }
key=${APP_KEYRING_PATH[vscode]}
source_file=${APP_SOURCE_PATH[vscode]}
[[ $key == "$tmp"/* && $source_file == "$tmp"/* ]]
mkdir -p "${key%/*}" "${source_file%/*}"
touch "$key" "$source_file"
printf 'Signed-By: %s\n' "$key" > "${source_file%/*}/shared.sources"
remove_app vscode
[[ -f $key && ! -e $source_file ]]
: > "${source_file%/*}/shared.sources"
remove_app vscode
[[ ! -e $key ]]
