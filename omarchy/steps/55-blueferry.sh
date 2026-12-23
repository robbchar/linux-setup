#!/usr/bin/env bash
# Step: blueferry — iPhone messages over Bluetooth, with a bar widget
set -euo pipefail
# shellcheck source=../../lib/common.sh
source "$REPO_DIR/lib/common.sh"

# Not in the Arch repos or the AUR, so `omarchy update` doesn't upgrade it. To
# upgrade: change the version and both checksums (SHA256SUMS in the release).
version=0.9.1-1
release_url="https://github.com/erikwb/blueferry/releases/download/v${version%-*}"
declare -A checksums=(
  [blueferry-backend]=68bcb46049b610c1e20c7d73881a03a423ccb86edc1ce896330ff2a334294227
  [blueferry-quickshell]=ac1059cda1c2890d72ba37f822355a2dc1c9bbbe34dc6c0595f8ea6c2efe0a87
)
plugin_id=io.github.erikwb.blueferry
plugin_url=https://github.com/erikwb/omarchy-blueferry.git

# --- Packages. The two must be the same version, so they install together.
# Installing restarts Bluetooth.
outdated=0
for pkg in "${!checksums[@]}"; do
  installed="$(pacman -Q "$pkg" 2>/dev/null | cut -d' ' -f2 || true)"
  if [[ -z "$installed" || "$(vercmp "$installed" "$version")" -lt 0 ]]; then outdated=1; fi
done

if [[ "$outdated" == 0 ]]; then
  skip "BlueFerry $version or newer already installed"
else
  downloads="$(mktemp -d)"
  trap 'rm -rf "$downloads"' EXIT
  files=()
  for pkg in "${!checksums[@]}"; do
    file="$pkg-$version-any.pkg.tar.zst"
    run curl -fsSL -o "$downloads/$file" "$release_url/$file"
    if [[ "$DRY_RUN" != 1 ]]; then
      sha256sum --check --quiet <<<"${checksums[$pkg]}  $downloads/$file" ||
        die "$file doesn't match its checksum"
    fi
    files+=("$downloads/$file")
  done
  run sudo pacman -U --needed "${files[@]}"
  ok "installed BlueFerry $version"
fi

# --- Bar widget. Pairing is by hand: click its phone icon, then Pair iPhone.
if [[ -d "$HOME/.config/omarchy/plugins/$plugin_id" ]]; then
  skip "BlueFerry bar widget already added"
else
  run omarchy plugin add "$plugin_url" --yes
  run omarchy plugin enable "$plugin_id" --section right
  ok "added the BlueFerry bar widget"
fi

# --- Keep the iPhone's sound on the phone; otherwise its podcasts jump here from
# the AirPods on reconnect. Needs the phone connected. A choice of "pc" is kept.
# `blueferry audio` exits 1 while the phone is away but still prints the choice.
audio_status="$(blueferry audio 2>/dev/null || true)"
case "$audio_status" in
  *"Remembered audio choice: phone."*) skip "iPhone sound already stays on the phone" ;;
  *"Remembered audio choice: pc."*) skip "iPhone sound is set to play here; leaving it" ;;
  *"Phone audio plays on "*)
    run blueferry audio phone
    ok "iPhone sound stays on the phone"
    warn "this restarts WirePlumber; reconnect any Bluetooth speaker that drops"
    ;;
  *) skip "iPhone not connected; pair or connect it, then: bash install.sh --only blueferry" ;;
esac
