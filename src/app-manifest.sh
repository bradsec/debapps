#!/usr/bin/env bash

# Application metadata and download resolvers for manifest-driven installers.

fetch_metadata() {
    check_address "$1"
    curl -q -fsSL --proto '=https' --connect-timeout 8 --max-time 25 "$1"
}

github_asset() {
    fetch_metadata "https://api.github.com/repos/$1/releases$2" | python3 -I -c '
import json, re, sys
releases = json.load(sys.stdin)
if isinstance(releases, dict):
    releases = [releases]
for release in releases:
    if release["prerelease"] or release["draft"]:
        continue
    for asset in release["assets"]:
        url = asset["browser_download_url"]
        if url.startswith("https://github.com/" + sys.argv[1] + "/releases/download/") and re.fullmatch(sys.argv[2], asset["name"]):
            print(url)
            sys.exit()
sys.exit("No matching release asset for " + sys.argv[1])
' "$1" "$3"
}

resolve_bitwarden_deb_url() {
    # The clients repository publishes browser, mobile and desktop releases together.
    github_asset bitwarden/clients '?per_page=20' 'bit-Bitwarden-[0-9.]+-amd64\.deb'
}

resolve_joplin_appimage_url() {
    github_asset laurent22/joplin /latest 'Joplin-[0-9.]+\.AppImage'
}

resolve_standardnotes_appimage_url() {
    github_asset standardnotes/app /latest 'standard-notes-[0-9.]+-linux-x86_64\.AppImage'
}

resolve_obsidian_appimage_url() {
    github_asset obsidianmd/obsidian-releases /latest 'Obsidian-[0-9.]+\.AppImage'
}

resolve_cursor_deb_url() {
    local arch
    case $(uname -m) in
        x86_64) arch=x64 ;;
        aarch64) arch=arm64 ;;
        *) return 1 ;;
    esac
    fetch_metadata "https://cursor.com/api/download?platform=linux-${arch}&releaseTrack=stable" |
        python3 -I -c 'import json, sys; print(json.load(sys.stdin)["debUrl"])'
}

resolve_tor_archive_url() {
    fetch_metadata "https://aus1.torproject.org/torbrowser/update_3/release/download-linux-x86_64.json" |
        python3 -I -c 'import json, sys; print(json.load(sys.stdin)["binary"])'
}

resolve_sublime_source() {
    echo "deb [signed-by=/usr/share/keyrings/sublimehq.gpg] https://download.sublimetext.com/ apt/stable/"
}

function resolve_onlyoffice_source() {
    echo "deb [signed-by=/usr/share/keyrings/onlyoffice.gpg] https://download.onlyoffice.com/repo/debian squeeze main"
}

function resolve_firefox_source() {
    cat <<'EOF'
Types: deb
URIs: https://packages.mozilla.org/apt
Suites: mozilla
Components: main
Architectures: amd64
Signed-By: /etc/apt/keyrings/packages.mozilla.org.asc
EOF
}

function resolve_firefox_pin() {
    cat <<'EOF'
Package: *
Pin: origin packages.mozilla.org
Pin-Priority: 1000

Package: firefox*
Pin: release o=Ubuntu
Pin-Priority: -1
EOF
}

function resolve_vscode_source() {
    cat <<'EOF'
Types: deb
URIs: https://packages.microsoft.com/repos/code
Suites: stable
Components: main
Architectures: amd64 arm64 armhf
Signed-By: /usr/share/keyrings/microsoft.gpg
EOF
}

function resolve_vscode_pin() {
    cat <<'EOF'
Package: code
Pin: origin "packages.microsoft.com"
Pin-Priority: 9999
EOF
}

function resolve_discord_deb_url() {
    echo "https://discord.com/api/download?platform=linux&format=deb"
}

function resolve_slack_deb_url() {
    local slack_version
    slack_version="$(fetch_metadata https://slack.com/downloads/linux \
        | sed -n 's/.*<span class="page-downloads__hero__meta-text__version">Version \([^<]\+\)<\/span>.*/\1/p')"
    [[ $slack_version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || return 1
    echo "https://downloads.slack-edge.com/desktop-releases/linux/x64/${slack_version}/slack-desktop-${slack_version}-amd64.deb"
}

function resolve_zoom_deb_url() {
    echo "https://zoom.us/client/latest/zoom_amd64.deb"
}

function resolve_threema_deb_url() {
    echo "https://releases.threema.ch/web-electron/v1/release/Threema-Latest.deb"
}

function resolve_chrome_deb_url() {
    echo "https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb"
}

function resolve_postman_archive_url() {
    echo "https://dl.pstmn.io/download/latest/linux64"
}

register_app --id bitwarden --group password --name "Bitwarden" --type deb --package bitwarden --resolver resolve_bitwarden_deb_url || return 1
register_app --id keepassxc --group password --name "KeePassXC" --type apt --package keepassxc || return 1

register_app --id joplin --group note --name "Joplin" --type appimage --package joplin --resolver resolve_joplin_appimage_url || return 1
register_app --id standardnotes --group note --name "Standard Notes" --type appimage --package standardnotes --resolver resolve_standardnotes_appimage_url || return 1
register_app --id obsidian --group note --name "Obsidian" --type appimage --package obsidian --resolver resolve_obsidian_appimage_url || return 1

register_app --id signal --group messenger --name "Signal" --type apt-repo --package signal-desktop \
    --index-url "https://updates.signal.org/desktop/apt/dists/xenial/InRelease" \
    --key-url "https://updates.signal.org/desktop/apt/keys.asc" \
    --keyring-path "/usr/share/keyrings/signal-desktop-keyring.gpg" \
    --source-url "https://updates.signal.org/static/desktop/apt/signal-desktop.sources" \
    --source-path "/etc/apt/sources.list.d/signal-desktop.sources" \
    --remove-file "/etc/apt/sources.list.d/signal.list" \
    --remove-file "/etc/apt/sources.list.d/signal-desktop.sources" \
    --remove-file "/usr/share/keyrings/signal-desktop-keyring.gpg" || return 1
register_app --id threema --group messenger --name "Threema" --type deb --package threema --resolver resolve_threema_deb_url || return 1
register_app --id thunderbird --group messenger --name "Thunderbird" --type apt || return 1

register_app --id libreoffice --group office --name "LibreOffice" --type apt --package libreoffice || return 1
register_app --id onlyoffice --group office --name "OnlyOffice" --type apt-repo --package onlyoffice-desktopeditors \
    --index-url "https://download.onlyoffice.com/repo/debian/dists/squeeze/InRelease" \
    --key-url "https://download.onlyoffice.com/GPG-KEY-ONLYOFFICE" \
    --keyring-path "/usr/share/keyrings/onlyoffice.gpg" \
    --source-resolver resolve_onlyoffice_source \
    --source-path "/etc/apt/sources.list.d/onlyoffice.list" \
    --remove-file "/etc/apt/sources.list.d/onlyoffice.list" \
    --remove-file "/usr/share/keyrings/onlyoffice.gpg" || return 1

register_app --id discord --group collab --name "Discord" --type deb --package discord --resolver resolve_discord_deb_url || return 1
register_app --id slack --group collab --name "Slack" --type deb --package slack-desktop --resolver resolve_slack_deb_url || return 1
register_app --id zoom --group collab --name "Zoom" --type deb --package zoom --resolver resolve_zoom_deb_url || return 1

register_app --id firefox --group web --name "Firefox" --type apt-repo --package firefox \
    --index-url "https://packages.mozilla.org/apt/dists/mozilla/InRelease" \
    --key-url "https://packages.mozilla.org/apt/repo-signing-key.gpg" \
    --keyring-path "/etc/apt/keyrings/packages.mozilla.org.asc" \
    --key-fingerprint "35BAA0B33E9EB396F59CA838C0BA5CE6DC6315A3" \
    --source-resolver resolve_firefox_source \
    --source-path "/etc/apt/sources.list.d/mozilla.sources" \
    --pin-path "/etc/apt/preferences.d/mozilla" \
    --pin-resolver resolve_firefox_pin \
    --remove-file "/etc/apt/sources.list.d/mozilla.list" \
    --remove-file "/etc/apt/sources.list.d/mozilla.sources" \
    --remove-file "/etc/apt/preferences.d/mozilla" \
    --remove-file "/etc/apt/keyrings/packages.mozilla.org.asc" || return 1
register_app --id brave --group web --name "Brave" --type apt-repo --package brave-browser \
    --index-url "https://brave-browser-apt-release.s3.brave.com/dists/stable/InRelease" \
    --key-url "https://brave-browser-apt-release.s3.brave.com/brave-browser-archive-keyring.gpg" \
    --keyring-path "/usr/share/keyrings/brave-browser-archive-keyring.gpg" \
    --source-url "https://brave-browser-apt-release.s3.brave.com/brave-browser.sources" \
    --source-path "/etc/apt/sources.list.d/brave-browser-release.sources" \
    --remove-file "/etc/apt/sources.list.d/brave-browser.list" \
    --remove-file "/etc/apt/sources.list.d/brave-browser-release.list" \
    --remove-file "/etc/apt/sources.list.d/brave-browser-release.sources" \
    --remove-file "/usr/share/keyrings/brave-browser-archive-keyring.gpg" || return 1
register_app --id chrome --group web --name "Google Chrome" --type deb --package google-chrome-stable --resolver resolve_chrome_deb_url || return 1
register_app --id tor --group web --name "Tor Browser" --type archive --package tor-browser --resolver resolve_tor_archive_url || return 1
register_app --id postman --group web --name "Postman" --type archive --package postman --resolver resolve_postman_archive_url || return 1

register_app --id vscode --group codeedit --name "Visual Studio Code" --type apt-repo --package code \
    --index-url "https://packages.microsoft.com/repos/code/dists/stable/InRelease" \
    --key-url "https://packages.microsoft.com/keys/microsoft.asc" \
    --keyring-path "/usr/share/keyrings/microsoft.gpg" \
    --source-resolver resolve_vscode_source \
    --source-path "/etc/apt/sources.list.d/vscode.sources" \
    --pin-path "/etc/apt/preferences.d/code" \
    --pin-resolver resolve_vscode_pin \
    --remove-file "/etc/apt/sources.list.d/vscode.list" \
    --remove-file "/etc/apt/sources.list.d/vscode.sources" \
    --remove-file "/etc/apt/preferences.d/code" \
    --remove-file "/usr/share/keyrings/microsoft.gpg" || return 1
register_app --id vscodium --group codeedit --name "VSCodium" --type apt-repo --package codium \
    --index-url "https://repo.vscodium.dev/deb/dists/vscodium/InRelease" \
    --key-url "https://repo.vscodium.dev/vscodium.gpg" \
    --keyring-path "/usr/share/keyrings/vscodium.gpg" \
    --source-url "https://repo.vscodium.dev/vscodium.sources" \
    --source-path "/etc/apt/sources.list.d/vscodium.sources" \
    --remove-file "/etc/apt/sources.list.d/vscodium.list" \
    --remove-file "/etc/apt/sources.list.d/vscodium.sources" \
    --remove-file "/usr/share/keyrings/vscodium.gpg" || return 1
register_app --id cursor --group codeedit --name "Cursor" --type deb --package cursor --resolver resolve_cursor_deb_url || return 1
register_app --id sublime --group codeedit --name "Sublime Text" --type apt-repo --package sublime-text \
    --index-url "https://download.sublimetext.com/apt/stable/InRelease" \
    --key-url "https://download.sublimetext.com/sublimehq-pub.gpg" \
    --keyring-path "/usr/share/keyrings/sublimehq.gpg" \
    --source-resolver resolve_sublime_source \
    --source-path "/etc/apt/sources.list.d/sublimetext.list" \
    --remove-file "/etc/apt/sources.list.d/sublimetext.list" \
    --remove-file "/usr/share/keyrings/sublimehq.gpg" || return 1

register_app --id audacity --group multimedia --name "Audacity" --type apt || return 1
register_app --id kdenlive --group multimedia --name "Kdenlive" --type apt || return 1
register_app --id obs-studio --group multimedia --name "OBS Studio" --type apt || return 1
register_app --id vlc --group multimedia --name "VLC" --type apt || return 1

register_app --id gimp --group graphics --name "GIMP" --type apt || return 1
register_app --id inkscape --group graphics --name "Inkscape" --type apt || return 1

register_app --id qbittorrent --group networking --name "qBittorrent" --type apt || return 1
