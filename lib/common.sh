# Shared helpers for install.sh and steps/*.sh. Sourced, never run directly.
# shellcheck shell=bash

REPO_DIR="${REPO_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
DRY_RUN="${DRY_RUN:-0}"

if [[ -t 1 ]]; then
  C_RESET=$'\e[0m' C_BOLD=$'\e[1m' C_DIM=$'\e[2m'
  C_BLUE=$'\e[34m' C_GREEN=$'\e[32m' C_YELLOW=$'\e[33m' C_RED=$'\e[31m'
else
  C_RESET='' C_BOLD='' C_DIM='' C_BLUE='' C_GREEN='' C_YELLOW='' C_RED=''
fi

log()  { printf '%s==>%s %s\n' "$C_BLUE$C_BOLD" "$C_RESET" "$*"; }
ok() {
  if [[ "$DRY_RUN" == 1 ]]; then printf '  %s→%s would: %s\n' "$C_YELLOW" "$C_RESET" "$*"
  else printf '  %s✓%s %s\n' "$C_GREEN" "$C_RESET" "$*"; fi
}
skip() { printf '  %s·%s %s\n' "$C_DIM" "$C_RESET" "$*"; }
warn() { printf '  %s!%s %s\n' "$C_YELLOW" "$C_RESET" "$*" >&2; }
die()  { printf '%sERROR:%s %s\n' "$C_RED$C_BOLD" "$C_RESET" "$*" >&2; exit 1; }

# run CMD ARGS...   Execute a command that changes something.
# Under --dry-run it only prints the command. Every change goes through this.
run() {
  if [[ "$DRY_RUN" == 1 ]]; then
    printf '  %s[dry-run]%s %s\n' "$C_YELLOW" "$C_RESET" "$*"
    return 0
  fi
  "$@"
}

have() { command -v "$1" >/dev/null 2>&1; }

# True on Omarchy: the omarchy package and its CLI are installed.
is_omarchy() { [[ -d /usr/share/omarchy ]] && have omarchy; }

# link_path SRC DEST BACKUP_ROOT
# Makes DEST a symlink to SRC (a file or a folder). Does nothing if it already is.
# Anything else at DEST moves to BACKUP_ROOT first, under its path relative to ~.
# Sets LINK_RESULT to "already" or "linked", for callers that count.
LINK_RESULT=""
link_path() {
  local src="$1" dest="$2" backup_root="$3" rel
  rel="${dest#"$HOME"/}"
  if [[ -L "$dest" && "$(readlink -f "$dest")" == "$(readlink -f "$src")" ]]; then
    LINK_RESULT=already
    return 0
  fi
  if [[ -e "$dest" || -L "$dest" ]]; then
    run mkdir -p "$(dirname "$backup_root/$rel")"
    run mv "$dest" "$backup_root/$rel"
    warn "moved existing ~/$rel to $backup_root/"
  fi
  run mkdir -p "$(dirname "$dest")"
  run ln -s "$src" "$dest"
  ok "linked ~/$rel"
  LINK_RESULT=linked
}

# prune_links TARGET_ROOT MAXDEPTH DIR...
# Removes broken symlinks under each DIR that point into TARGET_ROOT, such as
# links left behind when a file moves or leaves the repo.
prune_links() {
  local root="$1" depth="$2" link
  shift 2
  while IFS= read -r -d '' link; do
    [[ -e "$link" ]] && continue
    [[ "$(readlink "$link")" == "$root"/* ]] || continue
    run rm "$link"
    ok "removed broken link ~/${link#"$HOME"/}"
  done < <(find "$@" -maxdepth "$depth" -xdev -type l -print0 2>/dev/null)
}

# True when booted from the Ubuntu live USB rather than an installed system.
# (Newer ISOs, or Ventoy, may not pass boot=casper, but the kernel still comes
# from /casper/ and casper still mounts / as an overlay named /cow.)
is_live_session() {
  grep -qE 'boot=casper|/casper/' /proc/cmdline 2>/dev/null ||
    [[ "$(findmnt -n -o SOURCE / 2>/dev/null)" == /cow ]]
}

# True if an apt package is installed.
# (These capture output instead of piping into `grep -q`: grep -q exits on the
# first match, the writer gets SIGPIPE, and under pipefail the check fails.)
pkg_installed() { [[ "$(dpkg-query -W -f='${Status}' "$1" 2>/dev/null)" == *'install ok installed'* ]]; }

# True if apt can install the package on this release (after `apt-get update`).
pkg_available() { [[ "$(apt-cache policy "$1" 2>/dev/null)" =~ Candidate:\ [^\(] ]]; }

# True if an apt source enables the universe component (deb822 .sources or one-line .list).
universe_enabled() {
  grep -rqsE '^[[:space:]]*(Components:|deb[[:space:]]).*[[:space:]]universe([[:space:]]|$)' \
    /etc/apt/sources.list /etc/apt/sources.list.d/
}

# write_root_file DEST [MODE] < content
# Writes stdin to a root-owned file, only if the content actually changed.
write_root_file() {
  local dest="$1" mode="${2:-0644}" tmp
  tmp="$(mktemp)"
  cat >"$tmp"
  if [[ -f "$dest" ]] && cmp -s "$tmp" "$dest"; then
    skip "$dest is up to date"
  else
    run sudo install -D -m "$mode" "$tmp" "$dest"
    ok "wrote $dest"
  fi
  rm -f "$tmp"
}

# append_once FILE MARKER LINE
# Appends LINE to FILE unless a line containing MARKER is already there.
append_once() {
  local file="$1" marker="$2" line="$3"
  if [[ -f "$file" ]] && grep -qF -- "$marker" "$file"; then
    skip "$file already has the $marker hook"
    return 0
  fi
  if [[ "$DRY_RUN" == 1 ]]; then
    printf '  %s[dry-run]%s append to %s: %s\n' "$C_YELLOW" "$C_RESET" "$file" "$line"
  else
    printf '\n%s\n' "$line" >>"$file"
    ok "added hook to $file"
  fi
}
