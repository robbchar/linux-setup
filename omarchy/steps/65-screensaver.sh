#!/usr/bin/env bash
# Step: screensaver — Matrix rain on every monitor
set -euo pipefail
# shellcheck source=../../lib/common.sh
source "$REPO_DIR/lib/common.sh"

# The effect is set in ~/.config/bash/screensaver.sh (linked by the dotfiles
# step). Omarchy launches the screensaver from a non-interactive shell, so the
# line that loads it goes above ~/.bashrc's interactive check, not at the end.
bashrc="$HOME/.bashrc"
marker="# screensaver (linux-setup)"
# shellcheck disable=SC2016  # single quotes on purpose: these are lines of .bashrc
hook='[ -f "$HOME/.config/bash/screensaver.sh" ] && . "$HOME/.config/bash/screensaver.sh"  '"$marker"
# shellcheck disable=SC2016
guard='[[ $- != *i* ]] && return'

if [[ -f "$bashrc" ]] && grep -qF -- "$marker" "$bashrc"; then
  skip "$bashrc already loads the screensaver setting"
elif [[ ! -f "$bashrc" ]] || ! grep -qxF -- "$guard" "$bashrc"; then
  warn "no '$guard' line in $bashrc; add this above its interactive check: $hook"
elif [[ "$DRY_RUN" == 1 ]]; then
  ok "add to $bashrc, above its interactive check: $hook"
else
  tmp="$(mktemp)"
  hook="$hook" guard="$guard" awk '
    $0 == ENVIRON["guard"] && !done { print ENVIRON["hook"]; done = 1 }
    { print }
  ' "$bashrc" >"$tmp"
  cat "$tmp" >"$bashrc"   # keeps the file's mode
  rm -f "$tmp"
  ok "$bashrc now loads the screensaver setting"
fi
