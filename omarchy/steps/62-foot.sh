#!/usr/bin/env bash
# Step: foot — right-click paste and copy-on-select in the terminal
set -euo pipefail
# shellcheck source=../../lib/common.sh
source "$REPO_DIR/lib/common.sh"

# The settings are in ~/.config/foot/linux-setup.ini (linked by the dotfiles
# step). foot.ini stays Omarchy's, since its font and text-size commands edit it.
foot_ini="$HOME/.config/foot/foot.ini"
include="include=~/.config/foot/linux-setup.ini"

if [[ ! -f "$foot_ini" ]]; then
  warn "no $foot_ini; run 'omarchy refresh config foot/foot.ini', then this step again"
elif [[ "$DRY_RUN" != 1 && ! -e "$HOME/.config/foot/linux-setup.ini" ]]; then
  warn "$HOME/.config/foot/linux-setup.ini isn't linked yet; run the dotfiles step first"
else
  # include only works in [main], and foot allows a section to appear twice.
  append_once "$foot_ini" "$include" "[main]"$'\n'"$include"
fi
