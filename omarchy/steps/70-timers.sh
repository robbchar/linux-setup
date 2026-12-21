#!/usr/bin/env bash
# Step: timers — turn on the systemd user timers (the weekly update reminder)
set -euo pipefail
# shellcheck source=../../lib/common.sh
source "$REPO_DIR/lib/common.sh"

# The unit files live in omarchy/home/.config/systemd/user/ and are linked by
# the dotfiles step; this only enables and starts them.
timers=(update-reminder.timer)

for timer in "${timers[@]}"; do
  if systemctl --user is-enabled --quiet "$timer" 2>/dev/null &&
     systemctl --user is-active --quiet "$timer"; then
    skip "$timer already on"
  else
    run systemctl --user daemon-reload
    run systemctl --user enable --now "$timer"
    ok "turned on $timer"
  fi
done
