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
# shellcheck disable=SC2034  # LINK_RESULT is read by the callers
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

# link_shell_plugin ID LABEL
# Links our Omarchy shell plugin ID and adds it to the right of the bar.
# Sets PLUGIN_RESULT to "already" or "added".
PLUGIN_RESULT=""
# shellcheck disable=SC2034  # PLUGIN_RESULT is read by the callers
link_shell_plugin() {
  local id="$1" label="$2"
  # The folder is linked whole: Omarchy refuses a plugin with symlinks inside
  # it, which is what the dotfiles step would make.
  link_path "$REPO_DIR/omarchy/plugins/$id" "$HOME/.config/omarchy/plugins/$id" \
    "$HOME/.dotfiles-backup/$(date +%Y%m%d-%H%M%S)"
  if [[ "$LINK_RESULT" == already ]]; then
    skip "$label already linked"
  else
    run omarchy-shell shell rescanPlugins
    # The shell scans in the background, and can't enable a plugin it hasn't found.
    if [[ "$DRY_RUN" != 1 ]]; then
      for _ in {1..20}; do
        if omarchy plugin list | grep -qF "$id"; then break; fi
        sleep 0.25
      done
    fi
  fi

  if jq -e --arg id "$id" '[.bar.layout[]?[]?.id] | index($id) != null' \
    "$HOME/.config/omarchy/shell.json" >/dev/null 2>&1; then
    skip "$label already on the bar"
    PLUGIN_RESULT=already
  else
    run omarchy plugin enable "$id" --section right
    ok "added $label to the bar"
    PLUGIN_RESULT=added
  fi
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
