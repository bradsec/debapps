#!/usr/bin/env bash

setup_repository() {
    local id=$1 dir=$2 key=${APP_KEYRING_PATH[$1]} fingerprint
    download_file "$dir/key" "${APP_KEY_URL[$id]}" || return 1
    fingerprint=$(gpg --batch --homedir "$dir" --with-colons --show-keys "$dir/key" |
        awk -F: '$1=="fpr" && !seen++ {print $10}') || return 1
    [[ -n $fingerprint && $fingerprint == "${APP_KEY_FINGERPRINT[$id]:-$fingerprint}" ]] || {
        print_message FAIL 'Invalid repository key or fingerprint mismatch.'
        return 1
    }
    if [[ $key == *.gpg ]] && grep -aq '^-----BEGIN PGP' "$dir/key"; then
        gpg --batch --dearmor < "$dir/key" > "$dir/keyring" || return 1
    else
        cp "$dir/key" "$dir/keyring" || return 1
    fi
    if [[ -n ${APP_SOURCE_URL[$id]} ]]; then
        download_file "$dir/source" "${APP_SOURCE_URL[$id]}" || return 1
    else
        "${APP_SOURCE_RESOLVER[$id]}" > "$dir/source" || return 1
    fi
    grep -Fq "$key" "$dir/source" || return 1
    install -Dm644 "$dir/keyring" "$key" &&
        install -Dm644 "$dir/source" "${APP_SOURCE_PATH[$id]}" || return 1
    if [[ -n ${APP_PIN_PATH[$id]} ]]; then
        "${APP_PIN_RESOLVER[$id]}" > "$dir/pin" &&
            install -Dm644 "$dir/pin" "${APP_PIN_PATH[$id]}" || return 1
    fi
}

image_entry() {
    printf '[Desktop Entry]\nType=Application\nName=%s\nExec=/opt/%s/%s.AppImage %%U\nIcon=debapps-%s\nCategories=Office;\n' \
        "${APP_NAME[$1]}" "$1" "$1" "$1"
}

image_launcher() {
    local file=$1 target=$2
    [[ -f $file && ! -L $file ]] &&
        grep -Fxq -e "Exec=\"$target\" %U" -e "Exec=$target %U" -- "$file"
}

cleanup_legacy_image() {
    local id=$1 file
    for file in /usr/share/applications/*.desktop; do
        [[ $file != "/usr/share/applications/$id.desktop" ]] || continue
        if [[ -f $file && ! -L $file ]] && grep -Fxq "Exec=\"/opt/$id/$id.AppImage\" %U" -- "$file"; then
            rm -f -- "$file" || return 1
        fi
    done
    # The old installer gave the user ownership of this log. Never follow its paths.
    rm -f -- "/opt/$id/install.log"
}

install_image() {
    local id=$1 dir=$2 target=/opt/$1/$1.AppImage
    [[ $(od -An -tx1 -N4 "$dir/image" | tr -d ' ') == 7f454c46 ]] || return 1
    local bin=/usr/local/bin/$1 desktop=/usr/share/applications/$1.desktop
    [[ ! -e $bin && ! -L $bin || $(readlink -- "$bin") == "$target" ]] || return 1
    [[ ! -e $desktop && ! -L $desktop ]] || image_launcher "$desktop" "$target" || return 1
    apt-get install -y libfuse2 || return 1
    [[ ! -L /opt/$id ]] || return 1
    install -d -m755 "/opt/$id" /usr/local/bin || return 1
    local staged
    staged=$(mktemp /opt/.debapps-image.XXXXXXXX) || return 1
    install -m755 "$dir/image" "$staged" &&
        mv -Tf "$staged" "$target" &&
        ln -sfnT "$target" "/usr/local/bin/$id" &&
        install -Dm644 "$ROOT/assets/images/$id-icon.png" "/usr/share/pixmaps/debapps-$id.png" || return 1
    image_entry "$id" > "$dir/desktop.desktop" &&
        desktop-file-validate "$dir/desktop.desktop" &&
        install -Dm644 "$dir/desktop.desktop" "$desktop" &&
        cleanup_legacy_image "$id"
}

vendor_apt_available() {
    local origin
    case $1 in
        chrome) origin='https://dl[.]google[.]com/linux/chrome(-stable)?/deb' ;;
        cursor) origin='https://downloads[.]cursor[.]com/aptrepo' ;;
        *) return 1 ;;
    esac
    LC_ALL=C apt-cache madison "${APP_PACKAGE[$1]}" |
        awk -v origin="$origin" '$3 && $5 ~ ("^" origin "/?$") {found=1} END {exit !found}'
}

install_app() (
    local id=$1 dir url package=${APP_PACKAGE[$1]}
    dir=$(mktemp -d /tmp/debapps.XXXXXXXX) || return 1
    trap 'rm -rf -- "$dir"' EXIT
    case ${APP_TYPE[$id]} in
        archive) install_archive "$id" ;;
        apt|apt-repo)
            if [[ ${APP_TYPE[$id]} == apt-repo && ( $2 != update || ! -s ${APP_SOURCE_PATH[$id]} ) ]]; then
                setup_repository "$id" "$dir" || return 1
            fi
            apt-get update && apt-get install -y "$package" ;;
        deb)
            if [[ $id == chrome || $id == cursor ]]; then
                apt-get update || return 1
                if vendor_apt_available "$id"; then
                    apt-get install -y "$package"
                    return $?
                fi
            fi
            url=$(resolve_app_download_url "$id") &&
                download_file "$dir/app.deb" "$url" &&
                [[ $(dpkg-deb -f "$dir/app.deb" Package) == "$package" ]] &&
                apt-get install -y "$dir/app.deb" ;;
        appimage)
            url=$(resolve_app_download_url "$id") &&
                download_file "$dir/image" "$url" &&
                install_image "$id" "$dir" ;;
        *) return 1 ;;
    esac
)

remove_repository_files() {
    local id=$1 file source key=${APP_KEYRING_PATH[$1]}
    local -a files
    read -ra files <<< "${APP_REMOVE_FILES[$id]}"
    for file in "${files[@]}"; do
        [[ $file == "$key" ]] || rm -f -- "$file" || return 1
    done
    for source in /etc/apt/sources.list /etc/apt/sources.list.d/*.{list,sources}; do
        [[ -f $source ]] || continue
        grep -Fq -- "$key" "$source" && return 0
        [[ $? == 1 ]] || return 1
    done
    rm -f -- "$key"
}

remove_app() {
    local id=$1 before after action name rest
    local -a packages=("${APP_PACKAGE[$1]}")
    case ${APP_TYPE[$id]} in
        archive) remove_archive "$id" ;;
        appimage)
            [[ ! -L /opt/$id ]] || return 1
            local target=/opt/$id/$id.AppImage bin=/usr/local/bin/$id desktop=/usr/share/applications/$id.desktop
            if [[ -L $bin && $(readlink -- "$bin") == "$target" ]]; then
                rm -f -- "$bin" || return 1
            fi
            if image_launcher "$desktop" "$target"; then
                rm -f -- "$desktop" || return 1
            fi
            cleanup_legacy_image "$id" &&
                rm -f -- "$target" "/usr/share/pixmaps/debapps-$id.png" ;;
        apt|deb|apt-repo)
            # Only include components that become unused with this removal.
            if [[ $id =~ ^(keepassxc|libreoffice|vlc|obs-studio|audacity|gimp|kdenlive)$ ]]; then
                before=$(LC_ALL=C apt-get -s autoremove) || return 1
                after=$(LC_ALL=C apt-get -s autoremove "$id") || return 1
                while read -r action name rest; do
                    [[ $action == Remv ]] || continue
                    case "$id:$name" in
                        keepassxc:keepassxc-*|libreoffice:libreoffice-*|vlc:vlc-*) ;;
                        audacity:audacity-data|gimp:gimp-data|kdenlive:kdenlive-data) ;;
                        # Debian's OBS plugins recommend VLC.
                        obs-studio:obs-plugins|obs-studio:vlc|obs-studio:vlc-*) ;;
                        *) continue ;;
                    esac
                    [[ $before == *"Remv $name "* ]] || packages+=("$name")
                done <<< "$after"
            fi
            apt-get remove -y "${packages[@]}" || return 1
            if [[ -n ${APP_REMOVE_FILES[$id]} ]]; then
                remove_repository_files "$id"
            fi ;;
        *) return 1 ;;
    esac
}
