#!/usr/bin/env bash
# Run as the invoking user so a home-directory symlink cannot redirect root writes.
set -eu
file=$HOME/.debapps_config
[[ ! -L $file && ( ! -e $file || -f $file ) ]] || exit 1
if [[ $1 == list ]]; then
    if [[ -f $file ]]; then
        awk -F'|' 'NF == 5 && $1 ~ /^[a-z0-9-]+$/ {print $1}' "$file"
    fi
    exit 0
fi
tmp=$(mktemp "$file.XXXXXXXX")
trap 'rm -f -- "$tmp"' EXIT
if [[ -f $file ]]; then
    awk -F'|' -v id="$2" '$1 != id' "$file" > "$tmp"
else
    printf '# DebApps managed applications\n# Format: app_id|name|type|package|installed_at\n' > "$tmp"
fi
if [[ $1 == record ]]; then
    printf '%s|%s|%s|%s|%s\n' "$2" "$3" "$4" "$5" "$(date -u +%FT%TZ)" >> "$tmp"
else
    [[ $1 == forget ]] || exit 2
fi
mv -T -- "$tmp" "$file"
