#!/usr/bin/env bash

postman_cache() {
    if command -v gtk-update-icon-cache >/dev/null && [[ -f /usr/share/icons/hicolor/index.theme ]]; then
        gtk-update-icon-cache -f /usr/share/icons/hicolor || return 1
    fi
    if command -v update-desktop-database >/dev/null; then
        update-desktop-database /usr/share/applications || return 1
    fi
}

check_postman_tree() {
    if [[ -L /opt/Postman || ( -e /opt/Postman && ! -f /opt/Postman/.debapps-managed ) ]]; then
        print_message FAIL "Move the unmanaged /opt/Postman aside before continuing."
        return 1
    fi
}

postman_file() {
    case $1 in
        /usr/local/bin/postman|/usr/sbin/postman)
            [[ -L $1 && $(readlink "$1") == /opt/Postman/Postman ]] ;;
        /usr/share/applications/postman.desktop)
            [[ -f $1 && ! -L $1 ]] && grep -Fxq 'Exec=/opt/Postman/Postman %U' "$1" ;;
        /usr/share/icons/hicolor/256x256/apps/postman.png)
            [[ -f $1 && ! -L $1 ]] && cmp -s "$1" /opt/Postman/app/resources/app/assets/icon.png ;;
        *) return 1 ;;
    esac
}

tor_desktop() {
    # shellcheck disable=SC2016 # Resolve HOME as the desktop user.
    runuser -u "$1" -- bash -eu -c '
        entry=$HOME/.local/share/applications/start-tor-browser.desktop
        browser=/opt/tor-browser/Browser/start-tor-browser
        if [[ -L $entry ]] || { [[ -e $entry ]] && ! grep "^Exec=" "$entry" | grep -Fq "$browser"; }; then
            [[ $1 == remove ]] && exit 0
            echo "Refusing to replace unrelated $entry" >&2
            exit 1
        fi
        if [[ $1 == remove ]]; then
            rm -f -- "$entry"
        else
            install -Dm644 /dev/stdin "$entry"
        fi
    ' bash "$2"
}

install_archive() (
    local app=$1 work url user icon
    case "$app" in
        tor)
            [[ ! -L /opt/tor-browser ]] || return 1
            if [[ ! -e /opt/tor-browser ]] &&
                LC_ALL=C apt-cache policy torbrowser-launcher | grep -Eq 'Candidate: [0-9]'; then
                apt-get install -y torbrowser-launcher
                return $?
            fi
            user=$(get_user) || return 1
            if [[ -z $user || $user == root ]]; then
                print_message FAIL "Run with sudo from a regular account to register Tor Browser."
                return 1
            fi
            ;;
        postman)
            check_postman_tree || return 1
            local file
            for file in /usr/local/bin/postman /usr/share/applications/postman.desktop; do
                if [[ -e $file || -L $file ]] && ! postman_file "$file"; then
                    print_message FAIL "Refusing to overwrite unrelated $file."
                    return 1
                fi
            done ;;
        *) return 1 ;;
    esac

    url=$(resolve_app_download_url "$app") || return 1
    mkdir -p /opt || return 1
    work=$(mktemp -d /opt/.debapps.XXXXXXXX) || return 1
    trap 'rm -rf -- "$work"' EXIT
    download_file "$work/download" "$url" || return 1

    case "$app" in
        tor)
            tar --no-same-owner -xf "$work/download" -C "$work" tor-browser || return 1
            [[ -x $work/tor-browser/Browser/start-tor-browser ]] || return 1
            cat > "$work/start-tor-browser.desktop" <<'DESKTOP' || return 1
[Desktop Entry]
Type=Application
Name=Tor Browser
Exec=/opt/tor-browser/Browser/start-tor-browser
Icon=/opt/tor-browser/Browser/browser/chrome/icons/default/default128.png
Categories=Network;WebBrowser;
DESKTOP
            desktop-file-validate "$work/start-tor-browser.desktop" || return 1
            mkdir -p /usr/local/bin || return 1
            chown -R "$user:" "$work/tor-browser" || return 1
            if [[ ! -e /opt/tor-browser && ! -L /opt/tor-browser ]]; then
                mv -T "$work/tor-browser" /opt/tor-browser || return 1
            else
                # Only the desktop user may write through the existing browser tree.
                [[ $(stat -c %U /opt/tor-browser) == "$user" ]] || return 1
                if [[ -d /opt/tor-browser/Browser/TorBrowser/Data ]]; then
                    rm -rf "$work/tor-browser/Browser/TorBrowser/Data" || return 1
                fi
                chmod 600 "$work/download" || return 1
                chmod 711 "$work" || return 1
                runuser -u "$user" -- cp -a --no-preserve=ownership "$work/tor-browser/." /opt/tor-browser/ || return 1
            fi
            ln -sfnT /opt/tor-browser/Browser/start-tor-browser /usr/local/bin/tor-browser || return 1
            chmod 644 "$work/start-tor-browser.desktop" || return 1
            tor_desktop "$user" install < "$work/start-tor-browser.desktop"
            ;;
        postman)
            tar --no-same-owner -xf "$work/download" -C "$work" Postman || return 1
            [[ -x $work/Postman/Postman ]] || return 1
            icon="$work/Postman/app/resources/app/assets/icon.png"
            file=/usr/share/icons/hicolor/256x256/apps/postman.png
            # A failed cache refresh can leave the incoming icon ahead of the app.
            if [[ -L $file || ( -e $file && ! -f $file ) ]] ||
                { [[ -f $file ]] && ! postman_file "$file" && ! cmp -s "$file" "$icon"; }; then
                print_message FAIL "Refusing to overwrite unrelated $file."
                return 1
            fi
            mkdir -p /usr/local/bin /usr/share/applications || return 1
            install -m644 /dev/null "$work/Postman/.debapps-managed" || return 1
            ln -sfnT /opt/Postman/Postman /usr/local/bin/postman || return 1
            if [[ -f $icon ]]; then
                install -Dm644 "$icon" "$file" || return 1
            fi
            cat > "$work/postman.desktop" <<'DESKTOP' || return 1
[Desktop Entry]
Name=Postman
Comment=Postman is an API platform for building and using APIs
GenericName=Postman
X-GNOME-FullName=Postman
Exec=/opt/Postman/Postman %U
Terminal=false
X-MultipleArgs=false
Type=Application
Icon=postman
Categories=Development;
StartupWMClass=Postman
StartupNotify=true
DESKTOP
            desktop-file-validate "$work/postman.desktop" || return 1
            install -m644 "$work/postman.desktop" /usr/share/applications/postman.desktop || return 1
            postman_cache || return 1
            if [[ -e /opt/Postman ]]; then
                trap - EXIT
                mv -T /opt/Postman "$work/previous" || return 1
            fi
            if ! mv -T "$work/Postman" /opt/Postman; then
                if [[ -d $work/previous ]] && ! mv -T "$work/previous" /opt/Postman; then
                    print_message FAIL "Recover the previous installation from $work/previous."
                else
                    rm -rf -- "$work"
                fi
                return 1
            fi
            trap 'rm -rf -- "$work"' EXIT
            ;;
    esac
)

remove_archive() {
    local app=$1 user
    case "$app" in
        tor)
            if [[ $(dpkg-query -W -f='${db:Status-Status}' torbrowser-launcher 2>/dev/null) == installed ]]; then
                apt-get remove -y torbrowser-launcher || return 1
            fi
            if [[ -d /opt/tor-browser ]]; then
                user=$(get_user) || return 1
                [[ -n $user && $user != root ]] || return 1
                [[ ! -L /opt/tor-browser && $(stat -c %U /opt/tor-browser) == "$user" ]] || return 1
                tor_desktop "$user" remove || return 1
                rm -rf /opt/tor-browser || return 1
            fi
            case $(readlink /usr/local/bin/tor-browser) in
                /opt/tor-browser/Browser/start-tor-browser|/opt/tor-browser/start-tor-browser.desktop)
                    rm -f /usr/local/bin/tor-browser ;;
            esac
            ;;
        postman)
            check_postman_tree || return 1
            local file
            for file in /usr/local/bin/postman /usr/sbin/postman /usr/share/applications/postman.desktop \
                /usr/share/icons/hicolor/256x256/apps/postman.png; do
                if postman_file "$file"; then
                    rm -f -- "$file" || return 1
                fi
            done
            rm -rf /opt/Postman || return 1
            postman_cache
            ;;
        *) return 1 ;;
    esac
}
