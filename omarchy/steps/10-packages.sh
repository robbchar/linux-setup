#!/usr/bin/env bash
# Step: packages — install the Arch and AUR packages listed in omarchy/packages/
set -euo pipefail
# shellcheck source=../../lib/common.sh
source "$REPO_DIR/lib/common.sh"

# Only what Omarchy doesn't install itself. `omarchy pkg add` and
# `omarchy pkg aur add` ask for your password (sudo) when they install.

# install_list FILE KIND INSTALL-COMMAND...
install_list() {
  local file="$1" kind="$2" pkg wanted=() missing=()
  shift 2
  mapfile -t wanted < <(sed -e 's/#.*//' -e 's/[[:space:]]//g' "$file" | grep -v '^$' || true)
  for pkg in "${wanted[@]}"; do
    omarchy pkg missing "$pkg" && missing+=("$pkg")
  done
  if [[ ${#missing[@]} -eq 0 ]]; then
    skip "all ${#wanted[@]} $kind packages already installed"
    return 0
  fi
  run "$@" "${missing[@]}"
  ok "installed ($kind): ${missing[*]}"
}

install_list "$REPO_DIR/omarchy/packages/pacman.txt" Arch omarchy pkg add
install_list "$REPO_DIR/omarchy/packages/aur.txt" AUR omarchy pkg aur add
