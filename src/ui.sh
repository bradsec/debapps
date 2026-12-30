#!/usr/bin/env bash

debapps_header() {
  local rows cols accent='' reset='' line
  if [[ -t 2 && ${TERM:-dumb} != dumb ]]; then
    read -r rows cols < <(stty size <&2) || rows=0
    if [[ ! -v NO_COLOR ]]; then
      case ${COLORTERM:-} in
        truecolor|24bit) accent=$'\e[38;2;215;65;107m' ;;
        *) [[ $TERM == *256color* ]] && accent=$'\e[38;5;161m' || accent=$'\e[31m' ;;
      esac
      reset=$'\e[0m'
    fi
    if (( cols >= 63 && rows >= 20 )) && [[ ${LC_ALL:-${LC_CTYPE:-${LANG:-}}} == *[Uu][Tt][Ff]-8* ]]; then
      printf '\n'
      while IFS= read -r line; do
        printf ' %s%s%s\n' "$accent" "$line" "$reset"
      done <<'BANNER'
███████   ██████ ███████   ██████  ███████  ███████   ███████
███  ███ ███     ███  ███ ███  ███ ███  ███ ███  ███ ███
███  ███ █████   ███████  ████████ ███████  ███████   ██████
███  ███ ███     ███  ███ ███  ███ ███      ███           ███
███████   ██████ ███████  ███  ███ ███      ███      ███████
BANNER
      printf '\n'
    fi
  fi
  printf ' debapps %s\n' "$VERSION"
} >&2

task_progress() {
  local width=$1 line=$2
  if (( width )); then
    if (( ${#line} >= width )); then
      line="${line:0:width-4}..."
    fi
    printf '\r\e[2K%s' "$line"
  else
    printf '%s\n' "$line"
  fi
}

menu_select() {
  local title=$1
  shift
  local -a options=("$@")
  local count=$# current=1 first=1 rows=0 cols=0 key seq number='' i marker
  (( count )) || return 1
  if [[ -t 0 && -t 2 && ${TERM:-dumb} != dumb ]]; then
    read -r rows cols < <(stty size) || rows=0
  fi
  if (( rows < 10 || cols < 32 )); then
    debapps_header
    printf '\n %s\n' "$title" >&2
    for ((i=1; i<=count; i++)); do
      printf ' %2d. %s\n' "$i" "${options[i-1]}" >&2
    done
    while true; do
      printf ' Select 1-%d or q to quit: ' "$count" >&2
      IFS= read -r number || return 1
      case $number in
        q|Q|$'\e') return 1 ;;
      esac
      if [[ $number =~ ^[1-9][0-9]*$ ]] && (( ${#number} <= ${#count} && number <= count )); then
        printf '%s\n' "$number"
        return
      fi
    done
  fi

  local visible=$((rows - 6))
  if (( cols >= 63 && rows >= 20 )); then
    visible=$((visible - 7))
  fi
  while true; do
    if [[ -n $number && $number != 0* ]] && (( number <= count )); then
      current=$number
    fi
    if (( current < first )); then first=$current; fi
    if (( current >= first + visible )); then first=$((current - visible + 1)); fi
    {
      printf '\e[H\e[2J'
      debapps_header
      printf '\n %-.*s  [%d/%d]\n\n' "$((cols - 13))" "$title" "$current" "$count"
      for ((i=first; i<=count && i<first+visible; i++)); do
        marker=' '
        if (( i == current )); then marker='>'; fi
        printf ' %s %2d. %.*s\n' "$marker" "$i" "$((cols - 9))" "${options[i-1]}"
      done
      printf '\n Arrows or #  Enter  q Quit  %s' "$number"
    } >&2
    IFS= read -rsn1 key || return 1
    case $key in
      q|Q|$'\004') return 1 ;;
      $'\e')
        IFS= read -rsn2 -t 0.15 seq || return 1
        case $seq in
          '[A'|OA) key=k ;;
          '[B'|OB) key=j ;;
          *) continue ;;
        esac ;;
    esac
    case $key in
      k) current=$(((current + count - 2) % count + 1)) ;;
      j) current=$((current % count + 1)) ;;
      [0-9])
        if (( ${#number} <= ${#count} )); then number+=$key; fi
        continue ;;
      '')
        if [[ -z $number || $number == "$current" ]]; then
          printf '\n' >&2
          printf '%d\n' "$current"
          return
        fi ;;
      $'\177'|$'\b') number=${number%?}; continue ;;
      *) continue ;;
    esac
    number=''
  done
}
