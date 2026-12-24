#!/usr/bin/env bash
# Step: settings — Omarchy settings changed through its CLI (12-hour clock, glassy bar, lock time)
set -euo pipefail
# shellcheck source=../../lib/common.sh
source "$REPO_DIR/lib/common.sh"

# These live in files Omarchy manages (~/.config/omarchy/shell.json), so they're
# changed with Omarchy's own commands rather than by owning the whole file.

# 12-hour clock with AM/PM, keeping Omarchy's weekday: "Monday 2:05 PM".
clock="dddd h:mm AP"
current="$(omarchy bar get omarchy.clock format 2>/dev/null || true)"
if [[ "$current" == "$clock" ]]; then
  skip "bar clock already shows '$clock'"
else
  run omarchy bar set omarchy.clock format "$clock"
  ok "bar clock now shows '$clock' (was '${current:-unset}')"
fi

# Glassy bar: a blurred, tinted strip, so the bar reads over any wallpaper.
background="glassy"
current="$(omarchy bar background 2>/dev/null || true)"
if [[ "$current" == "$background" ]]; then
  skip "bar background already $background"
else
  run omarchy bar background "$background"
  ok "bar background now $background (was '${current:-unset}')"
fi

# Lock after 15 minutes idle (Omarchy's default is 5), so the screensaver, which
# starts at 2:30, gets a longer run. No command sets this, so it goes through
# the helper `omarchy bar` itself uses to edit shell.json.
lock=900
current="$(jq -r '.idle.lock // empty' "$HOME/.config/omarchy/shell.json" 2>/dev/null || true)"
if [[ "$current" == "$lock" ]]; then
  skip "screen already locks after $lock seconds idle"
else
  # shellcheck disable=SC2016  # $NORMALIZE and $lock expand in the inner bash and jq
  run env OMARCHY_PATH="${OMARCHY_PATH:-/usr/share/omarchy}" bash -c '
    source omarchy-shell-config
    commit "$NORMALIZE | .idle.lock = \$lock" --argjson lock "$1"
  ' set-lock "$lock"
  ok "screen now locks after $lock seconds idle (was '${current:-unset}')"
fi
