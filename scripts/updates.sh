#!/usr/bin/env bash
# System updates for the shell's updater panel (UpdateService).
#   updates.sh check            list pending updates, one per line:
#                                 <source>\t<name>\t<old>\t<new>\t<download bytes>
#                               source = repo | aur | flatpak; "@error <source>" when a source fails
#   updates.sh run [repo] [aur] [flatpak]
#                               update the given sources in that order, streaming their output.
#                               Marker lines: "@stage <source>", "@result <source> <exit code>"
# Root comes from pkexec (the session's polkit agent asks for the password), once for the repos
# and once more if AUR packages are built. paru calls pkexec for every step (deps, each install,
# make-dep removal): --batchinstall folds the installs into one, and the polkit rule that
# setup.sh installs (scripts/polkit/49-cozytile-pacman.rules) keeps the password for 5 minutes.
# The output of the last run is kept in ~/.local/state/cozytile/updates.log.
set -u

LOG="${XDG_STATE_HOME:-$HOME/.local/state}/cozytile/updates.log"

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

# Keyed by ref (id/arch/branch): one app id can be installed on several branches.
# Columns go through awk because bash's read merges empty tab-separated fields (many runtimes
# have no version), which shifted the download size into the version column.
check_flatpak() {
  have flatpak || return 0
  local installed list
  installed=$(flatpak list --columns=ref,version 2>/dev/null)
  list=$(flatpak remote-ls --updates --columns=ref,version,download-size 2>/dev/null) || { echo "@error flatpak"; return 0; }
  [ -n "$list" ] || return 0
  awk -F'\t' 'NR == FNR { cur[$1] = $2; next }
    $1 != "" { sub(/^(app|runtime)\//, "", $1); split($1, r, "/"); name = r[1] (r[3] != "stable" && r[3] != "" ? " (" r[3] ")" : "")
      print "flatpak\t" name "\t" cur[$1] "\t" ($2 != "" ? $2 : "latest") "\t" $3 }' \
    <(printf '%s\n' "$installed") <(printf '%s\n' "$list") |
  while IFS= read -r line; do printf '%s%s\n' "${line%$'\t'*}"$'\t' "$(to_bytes "${line##*$'\t'}")"; done
}

# "12.3 MB" / "800 kB" -> bytes (flatpak prints human sizes)
to_bytes() {
  awk -v s="$1" 'BEGIN { n = s + 0; u = s; gsub(/[^A-Za-z]/, "", u)
    m = u ~ /^k/ ? 1e3 : u ~ /^M/ ? 1e6 : u ~ /^G/ ? 1e9 : 1; printf "%d", n * m }'
}

run_stage() {
  local src=$1 rc=0; shift
  echo "@stage $src"
  "$@" 2>&1 | tee -a "$LOG"; rc=${PIPESTATUS[0]}
  echo "@result $src $rc"
  return $rc
}

# A failed download (slow or broken mirror) aborts pacman before it installs anything. Files
# that did arrive stay in the cache, so one retry usually finishes the job. It asks for the
# password again.
run_repo() {
  local out rc
  out=$(mktemp) || return 1
  for try in 1 2; do
    pkexec /usr/bin/stdbuf -oL /usr/bin/pacman -Syu --noconfirm --noprogressbar --color never 2>&1 | tee "$out"
    rc=${PIPESTATUS[0]}
    [ "$rc" = 0 ] || [ $try = 2 ] && break
    grep -q 'failed to retrieve some files' "$out" || break
    echo ":: Some downloads failed, retrying"
  done
  rm -f "$out"
  return "$rc"
}

# paru aborts the whole run when one package's dependencies can't be resolved (e.g. an AUR
# kernel wanting a newer pahole than the repos ship). Skip the packages it names and retry,
# so the rest still update. Resolution fails before anything is built, so a retry is cheap.
run_aur() {
  local out skip="" names rc dir healed="" fixed clones="${XDG_CACHE_HOME:-$HOME/.cache}/paru/clone/"
  out=$(mktemp) || return 1
  while :; do
    paru -Sua --noconfirm --skipreview --batchinstall --color never --sudo pkexec ${skip:+--ignore "$skip"} 2>&1 | tee "$out"
    rc=${PIPESTATUS[0]}
    [ "$rc" = 0 ] && break
    # A cached clone missing HEAD/config (interrupted clone, cache cleaner) fails with "not a git
    # repository". Delete it so paru clones it again; each one only once.
    fixed=0
    if grep -q 'not a git repository' "$out"; then
      while read -r dir; do
        case $dir in "$clones"?*) ;; *) continue ;; esac
        case " $healed " in *" $dir "*) continue ;; esac
        git -C "$dir" rev-parse --git-dir >/dev/null 2>&1 && continue
        rm -rf -- "$dir" && healed="$healed $dir" && fixed=1 && echo ":: Removed broken clone ${dir##*/}, retrying"
      done < <(grep -oP 'command failed: \K[^:]+(?=: git )' "$out" | sort -u)
    fi
    [ $fixed = 1 ] && continue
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
    mkdir -p "${LOG%/*}"; : > "$LOG"
    fail=0
    for s in "$@"; do
      case $s in
        repo)    run_stage repo run_repo || fail=1 ;;
        # AUR packages build against the repo libraries: skip them if the repo upgrade failed
        aur)     if [ $fail = 0 ]; then run_stage aur run_aur || fail=1
                 else echo ":: Skipping AUR packages because the system update failed" | tee -a "$LOG"; fi ;;
        flatpak) run_stage flatpak stdbuf -oL flatpak update -y --noninteractive || fail=1 ;;
      esac
    done
    exit $fail ;;
  *) sed -n 2,9p "$0"; exit 2 ;;
esac
