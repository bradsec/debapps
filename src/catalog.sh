#!/usr/bin/env bash

declare -a ids=()
declare -A APP_NAME APP_TYPE APP_PACKAGE APP_RESOLVER APP_KEY_URL APP_KEYRING_PATH
declare -A APP_KEY_FINGERPRINT APP_SOURCE_PATH APP_SOURCE_RESOLVER APP_SOURCE_URL
declare -A APP_PIN_PATH APP_PIN_RESOLVER APP_REMOVE_FILES APP_INDEX_URL APP_GROUP

# shellcheck disable=SC2034 # Installation metadata is consumed in install.sh.
register_app() {
    [[ $1 == --id && $2 =~ ^[a-z0-9-]+$ ]] || return 1
    local id=$2
    shift 2
    [[ ! -v APP_NAME[$id] ]] || return 1
    ids+=("$id")
    APP_PACKAGE[$id]=$id
    while (( $# >= 2 )); do
        case $1 in
            --name) APP_NAME[$id]=$2 ;;
            --group) APP_GROUP[$id]=$2 ;;
            --type) APP_TYPE[$id]=$2 ;;
            --package) APP_PACKAGE[$id]=$2 ;;
            --resolver) APP_RESOLVER[$id]=$2 ;;
            --index-url) APP_INDEX_URL[$id]=$2 ;;
            --key-url) APP_KEY_URL[$id]=$2 ;;
            --keyring-path) APP_KEYRING_PATH[$id]=$2 ;;
            --key-fingerprint) APP_KEY_FINGERPRINT[$id]=$2 ;;
            --source-url) APP_SOURCE_URL[$id]=$2 ;;
            --source-path) APP_SOURCE_PATH[$id]=$2 ;;
            --source-resolver) APP_SOURCE_RESOLVER[$id]=$2 ;;
            --pin-path) APP_PIN_PATH[$id]=$2 ;;
            --pin-resolver) APP_PIN_RESOLVER[$id]=$2 ;;
            --remove-file) APP_REMOVE_FILES[$id]+="$2 " ;;
            *) printf 'Unknown field %s for %s\n' "$1" "$id" >&2; return 1 ;;
        esac
        shift 2
    done
    [[ $# == 0 && -n ${APP_NAME[$id]} && -n ${APP_GROUP[$id]} && -n ${APP_TYPE[$id]} ]]
}

resolve_app_download_url() {
    local url
    url=$("${APP_RESOLVER[$1]}") || return 1
    [[ $url =~ ^https://[^[:space:][:cntrl:]]+$ ]] || return 1
    printf '%s\n' "$url"
}

download_file() {
    curl -q -fSL --proto '=https' --connect-timeout 12 --max-time 1800 --progress-bar -o "$1" "$2" &&
        [[ -s $1 ]]
}

probe() {
    check_address "$1"
    curl -q -fsSLI --proto '=https' --connect-timeout 8 --max-time 25 -o /dev/null "$1"
}

check_source() {
    local id=$1 url
    case ${APP_TYPE[$id]} in
        apt)
            check_address "apt-cache policy ${APP_PACKAGE[$id]}"
            LC_ALL=C apt-cache policy "${APP_PACKAGE[$id]}" | awk '/Candidate:/ && $2 != "(none)" {ok=1} END {exit !ok}' ;;
        apt-repo)
            probe "${APP_KEY_URL[$id]}" || return 1
            if [[ -n ${APP_SOURCE_URL[$id]} ]]; then
                probe "${APP_SOURCE_URL[$id]}" || return 1
            fi
            probe "${APP_INDEX_URL[$id]}" ;;
        *)
            url=$(resolve_app_download_url "$id") && probe "$url" ;;
    esac
}
