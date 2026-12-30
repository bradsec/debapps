#!/usr/bin/env bash
set -o pipefail
VERSION=2026.12.31
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd) || exit 1

print_message() { printf '[%s] %s\n' "$1" "$2" >&2; }
get_user() { printf '%s\n' "${SUDO_USER:-$(id -un)}"; }

for module in catalog install archives ui app-manifest; do
    # shellcheck disable=SC1090
    source "$ROOT/src/$module.sh" || exit 1
done

groups=(password note messenger office collab web codeedit multimedia graphics networking)
titles=('Password managers' 'Notes' 'Messaging & email' 'Office' 'Collaboration' 'Browsers & API tools' 'Code editors' 'Multimedia' 'Graphics' 'Networking')

usage() {
    cat <<'HELP'
Manage desktop apps on Debian-based systems.

  ./debapps.sh                       Open the menu
  ./debapps.sh list                  Show IDs, formats and managed status
  ./debapps.sh check [ID]            Check one source or the whole catalog
  ./debapps.sh install ID            Install and record an app
  ./debapps.sh update ID|all         Refresh managed installs
  ./debapps.sh remove ID             Remove an app after confirmation

Examples
  ./debapps.sh check joplin
  ./debapps.sh install joplin
  ./debapps.sh update all

Install, update and remove use sudo and may prompt for your password.
Use --version for the release or --help for this guide.
HELP
}

state() {
    if (( EUID == 0 )) && [[ -n $SUDO_USER ]]; then
        runuser -u "$SUDO_USER" -- bash "$ROOT/src/state.sh" "$@"
    else
        bash "$ROOT/src/state.sh" "$@"
    fi
}

managed() { [[ $'\n'$records$'\n' == *$'\n'"$1"$'\n'* ]]; }

apply_action() {
    local action=$1 id=$2
    case $action in
        check) check_source "$id" ;;
        install|update)
            install_app "$id" "$action" &&
                state record "$id" "${APP_NAME[$id]}" "${APP_TYPE[$id]}" "${APP_PACKAGE[$id]}" ;;
        remove) remove_app "$id" && state forget "$id" ;;
    esac
}

check_address() {
    [[ ${action:-} == check && -n ${task:-} ]] || return 0
    if (( width )); then
        task_progress "$width" "$task  $1" >&3
    else
        printf '  %s\n' "$1" >&3
    fi
}

run_task() {
    local line
    if (( width )) && [[ $action != check ]]; then
        # Leave prompts and diagnostics on stderr, compact package status on stdout.
        apply_action "$action" "$id" | while IFS= read -r line; do
            line=${line%$'\r'}
            [[ -n $line ]] || continue
            task_progress "$width" "$task  ${line##*$'\r'}"
        done
    else
        apply_action "$action" "$id"
    fi
}

batch() (
    local action=$1 id answer failed=0 n=0 task width=0
    shift
    local target=${1:-}
    if [[ $action == update && $target == all ]]; then
        set -- "${tracked[@]}"
    fi
    if (( ! $# )); then
        print_message INFO 'No managed apps. Use install ID first.'
        return 0
    fi
    if [[ $action != check ]]; then
        if (( EUID != 0 )); then
            if ! command -v sudo >/dev/null; then
                print_message FAIL 'Install sudo or run DebApps as root to change applications.'
                return 1
            fi
            print_message INFO "DebApps needs administrator privileges to $action ${APP_NAME[$target]:-all managed apps}."
            exec sudo -- "$ROOT/debapps.sh" "$action" "$target"
        fi
        exec 9>/run/debapps.lock || return 1
        flock -n 9 || { print_message FAIL 'Another DebApps operation is active.'; return 1; }
    fi
    if [[ $action == remove ]]; then
        [[ $1 != tor ]] || print_message WARN 'Removal deletes the Tor profile under /opt/tor-browser.'
        printf 'Remove %s (%s)? [y/N] ' "${APP_NAME[$1]}" "${APP_PACKAGE[$1]}" >&2
        read -r answer && [[ $answer == [yY] ]] || return 1
    fi
    # Keep progress out of resolver command substitutions.
    exec 3>&1
    if [[ -t 1 && ${TERM:-dumb} != dumb ]]; then
        read -r _ width < <(stty size <&3) || width=0
        (( width >= 10 )) || width=0
    fi
    for id in "$@"; do
        printf -v task '[%d/%d] %s %s' "$((++n))" "$#" "$action" "${APP_NAME[$id]}"
        task_progress "$width" "$task"
        if run_task; then
            if (( ! width )); then printf '  OK    %s\n' "$id"; fi
        else
            if (( width )); then printf '\n'; fi
            printf '  FAIL  %s\n' "$id" >&2
            ((failed+=1))
        fi
    done
    if (( width )); then printf '\r\e[2K'; fi
    printf '%d succeeded, %d failed\n' "$((n-failed))" "$failed"
    (( failed == 0 ))
)

# shellcheck disable=SC2154 # ids is populated by src/catalog.sh
refresh() {
    local id
    records=$(state list) || { print_message FAIL 'Cannot read ~/.debapps_config.'; return 1; }
    tracked=()
    for id in "${ids[@]}"; do
        if managed "$id"; then tracked+=("$id"); fi
    done
}

pause_menu() { read -rp 'Press Enter to return ' _; }

browse() {
    local group=$1 title=$2 id pick action label
    local -a apps labels actions
    while refresh; do
        apps=() labels=()
        for id in "${ids[@]}"; do
            if [[ $group == managed ]]; then
                managed "$id" || continue
            else
                [[ ${APP_GROUP[$id]} == "$group" ]] || continue
            fi
            apps+=("$id")
            printf -v label '%-21s %s' "${APP_NAME[$id]}" "${APP_TYPE[$id]}"
            managed "$id" && label+='  [managed]'
            labels+=("$label")
        done
        if (( ! ${#apps[@]} )); then
            print_message INFO 'No managed apps yet.'
            pause_menu
            return
        fi
        pick=$(menu_select "$title" "${labels[@]}" 'Check these sources' 'Back') || return
        if (( pick == ${#apps[@]}+1 )); then
            batch check "${apps[@]}"
        elif (( pick <= ${#apps[@]} )); then
            id=${apps[pick-1]}
            actions=(install check remove)
            if managed "$id"; then actions[0]=update; fi
            pick=$(menu_select "${APP_NAME[$id]} / $id" "${actions[0]^}" 'Check source' 'Remove' 'Back') || continue
            (( pick <= 3 )) || continue
            action=${actions[pick-1]}
            batch "$action" "$id"
        else
            return
        fi
        pause_menu || return
    done
}

menu() {
    local pick i
    while refresh; do
        pick=$(menu_select "Catalog / ${#ids[@]} apps" "${titles[@]}" "Managed apps (${#tracked[@]})" \
            'Update all managed apps' 'Check all sources' 'Quit') || return 0
        i=$((pick-1))
        if (( i < ${#groups[@]} )); then
            browse "${groups[i]}" "${titles[i]}"
            continue
        fi
        case $((i - ${#groups[@]})) in
            0) browse managed 'Managed apps' ;;
            1) batch update all; pause_menu ;;
            2) batch check "${ids[@]}"; pause_menu ;;
            3) return 0 ;;
        esac
    done
}

main() {
    local id mark i
    case "$#:$1" in
        0:) menu; return ;;
        1:--version) printf 'debapps %s\n' "$VERSION"; return ;;
        1:--help|1:-h) usage; return ;;
        1:list)
            refresh || return 1
            for id in "${ids[@]}"; do
                mark=''
                managed "$id" && mark=managed
                printf '%-20s %-22s %-10s %s\n' "$id" "${APP_NAME[$id]}" "${APP_TYPE[$id]}" "$mark"
            done
            return ;;
        1:check) batch check "${ids[@]}"; return ;;

    esac
    if [[ $# == 2 && $1 == update && $2 == all ]]; then
        refresh && batch update all
        return
    fi
    if [[ $# == 2 && $1 == category ]]; then
        for i in "${!groups[@]}"; do
            if [[ $2 == "${groups[i]}" ]]; then browse "$2" "${titles[i]}"; return 0; fi
        done
    fi
    if [[ $# != 2 || ! $1 =~ ^(check|update|install|remove)$ || ! $2 =~ ^[a-z0-9-]+$ || ! -v APP_NAME[$2] ]]; then
        print_message FAIL 'Invalid command or app ID. See ./debapps.sh --help and ./debapps.sh list.'
        return 2
    fi
    if [[ $1 == update ]]; then
        refresh || return 1
        managed "$2" || { print_message FAIL "Unmanaged app. Use ./debapps.sh install $2 first."; return 1; }
    fi
    batch "$1" "$2"
}

main "$@"
