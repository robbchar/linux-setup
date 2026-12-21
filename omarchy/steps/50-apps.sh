#!/usr/bin/env bash
# Step: apps — VS Code, Yarn through corepack, Linear web app, no Spotify web app
set -euo pipefail
# shellcheck source=../../lib/common.sh
source "$REPO_DIR/lib/common.sh"

# Chrome, Obsidian, Claude Code and Claude Desktop come with Omarchy, and
# Discord is one of its web apps. TIDAL Hi-Fi is in packages/aur.txt.

# --- VS Code: Omarchy's curated installer (Omarchy theme, gnome-keyring for
# secrets, VS Code's own updater off). It also overwrites
# ~/.config/Code/User/settings.json and opens VS Code, so it only runs when
# VS Code is missing.
if have code; then
  skip "VS Code already installed"
else
  run omarchy install editor vscode
  ok "installed VS Code"
fi

# --- Yarn: corepack (from packages/pacman.txt) adds a yarn shim to
# ~/.local/bin, no sudo. Arch's own yarn package is the old 1.x line.
# Outside a project you get the latest stable Yarn; inside one, the project's
# packageManager field picks the version.
if have yarn; then
  skip "yarn already installed"
elif have corepack || [[ "$DRY_RUN" == 1 ]]; then
  run mkdir -p "$HOME/.local/bin"
  run corepack enable --install-directory "$HOME/.local/bin" yarn
  run corepack install --global yarn@stable
  ok "enabled yarn through corepack"
else
  warn "corepack isn't installed (it's in omarchy/packages/pacman.txt); run: bash install.sh --only packages,apps"
fi

# --- Spotify: one of Omarchy's default web apps, not used here. (Its
# Super+Shift+M binding is dropped in hypr/bindings.lua.)
if [[ -f "$HOME/.local/share/applications/Spotify.desktop" ]]; then
  run omarchy webapp remove Spotify
  ok "removed the Spotify web app"
else
  skip "no Spotify web app"
fi

# --- Linear: a web app, opened at login by hypr/autostart.lua. An empty icon
# argument makes Omarchy fetch the site's own icon.
if [[ -f "$HOME/.local/share/applications/Linear.desktop" ]]; then
  skip "Linear web app already installed"
else
  run omarchy webapp install Linear https://linear.app ""
  ok "installed the Linear web app"
fi
