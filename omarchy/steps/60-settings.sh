#!/usr/bin/env bash
# Step: settings — Omarchy settings changed through its CLI (12-hour clock, glassy bar)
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
