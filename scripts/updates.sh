#!/usr/bin/env bash
# System updates for the shell's updater panel (UpdateService).
#   updates.sh check            list pending updates, one per line:
#                                 <source>\t<name>\t<old>\t<new>\t<download bytes>
#                               source = repo | aur | flatpak; "@error <source>" when a source fails
#   updates.sh run [repo] [aur] [flatpak]
#                               update the given sources in that order, streaming their output.
#                               Marker lines: "@stage <source>", "@result <source> <exit code>"
# Root comes from pkexec (the session's polkit agent asks for the password), once for the repos
# and once more if AUR packages are built (paru calls pkexec to install them).
set -u

have() { command -v "$1" >/dev/null 2>&1; }

check_repo() {
  have checkupdates || return 0
  local list rc db="${CHECKUPDATES_DB:-${TMPDIR:-/tmp}/checkup-db-${UID}}"
  list=$(checkupdates --nocolor 2>/dev/null); rc=$?
  [ $rc -eq 2 ] && return 0                  # 2 = nothing to update
  [ $rc -ne 0 ] && { echo "@error repo"; return 0; }
  # download sizes from the temporary db checkupdates just synced (0 when already cached)
  declare -A size=()
  while read -r n s; do size[$n]=$s; done < <(pacman -Sup --dbpath "$db" --logfile /dev/null --print-format '%n %s' 2>/dev/null)
  while read -r n old _ new _; do
    [ -n "$n" ] && printf 'repo\t%s\t%s\t%s\t%s\n' "$n" "$old" "$new" "${size[$n]:-0}"
  done <<< "$list"
}

check_aur() {
  have paru || return 0
  local list rc
  list=$(paru -Qua --color never 2>/dev/null); rc=$?
  [ $rc -gt 1 ] && { echo "@error aur"; return 0; }
  while read -r n old _ new _; do
    [ -n "$n" ] && printf 'aur\t%s\t%s\t%s\t0\n' "$n" "$old" "$new"
  done <<< "$list"
}

check_flatpak() {
  have flatpak || return 0
  declare -A cur=()
  while IFS=$'\t' read -r id ver; do cur[$id]=$ver; done < <(flatpak list --columns=application,version 2>/dev/null)
  local list
  list=$(flatpak remote-ls --updates --columns=application,version,download-size 2>/dev/null) || { echo "@error flatpak"; return 0; }
  while IFS=$'\t' read -r id ver dl; do
    [ -n "$id" ] || continue
    printf 'flatpak\t%s\t%s\t%s\t%s\n' "$id" "${cur[$id]:-}" "${ver:-latest}" "$(to_bytes "$dl")"
  done <<< "$list"
}

# "12.3 MB" / "800 kB" -> bytes (flatpak prints human sizes)
to_bytes() {
  awk -v s="$1" 'BEGIN { n = s + 0; u = s; gsub(/[^A-Za-z]/, "", u)
    m = u ~ /^k/ ? 1e3 : u ~ /^M/ ? 1e6 : u ~ /^G/ ? 1e9 : 1; printf "%d", n * m }'
}

run_stage() {
  local src=$1 rc=0; shift
  echo "@stage $src"
  "$@" 2>&1; rc=$?
  echo "@result $src $rc"
  return $rc
}

# paru aborts the whole run when one package's dependencies can't be resolved (e.g. an AUR
# kernel wanting a newer pahole than the repos ship). Skip the packages it names and retry,
# so the rest still update. Resolution fails before anything is built, so a retry is cheap.
run_aur() {
  local out skip="" names rc
  out=$(mktemp) || return 1
  while :; do
    paru -Sua --noconfirm --skipreview --color never --sudo pkexec ${skip:+--ignore "$skip"} 2>&1 | tee "$out"
    rc=${PIPESTATUS[0]}
    [ "$rc" = 0 ] && break
    names=$(grep -oP '\(wanted by: \K[^)]+' "$out" | tr -s ', ' '\n' | grep -vxF -e '' ${skip:+-e "${skip//,/$'\n'}"} | sort -u | paste -sd,)
    [ -n "$names" ] || break                 # some other failure, or nothing new to skip
    skip=${skip:+$skip,}$names
    echo ":: Skipping $names (unresolvable dependencies), retrying the rest"
  done
  [ -n "$skip" ] && echo ":: Not updated: $skip"
  rm -f "$out"
  return "$rc"
}

case "${1:-}" in
  check)
    check_repo; check_aur; check_flatpak ;;
  run)
    shift
    fail=0
    for s in "$@"; do
      case $s in
        repo)    run_stage repo pkexec /usr/bin/stdbuf -oL /usr/bin/pacman -Syu --noconfirm --noprogressbar --color never || fail=1 ;;
        # AUR packages build against the repo libraries: skip them if the repo upgrade failed
        aur)     [ $fail = 0 ] && { run_stage aur run_aur || fail=1; } ;;
        flatpak) run_stage flatpak stdbuf -oL flatpak update -y --noninteractive || fail=1 ;;
      esac
    done
    exit $fail ;;
  *) sed -n 2,9p "$0"; exit 2 ;;
esac
