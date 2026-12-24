#!/usr/bin/env bash
# keymap.sh lock|unlock: use the keymap that ignores Caps Lock, or the usual one.
set -euo pipefail

keymap="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/ignore-caps.xkb"

# Every monitor's bar runs this at once.
exec 9>"$XDG_RUNTIME_DIR/lock-caps.lock"
flock 9

get() {
  local value
  value="$(hyprctl getoption "input:$1" -j | jq -er .str)"
  if [[ "$value" != "[[EMPTY]]" ]]; then printf '%s' "$value"; fi
}

set_keymap() {
  [[ "$1" != *[\"\\]* ]] || { echo "keymap: can't quote $1" >&2; return 1; }
  [[ "$(hyprctl eval "hl.config({ input = { kb_file = \"$1\" } })")" == ok ]]
}

current="$(get kb_file)"
case "${1:-}" in
  lock)
    # The keymap is plain US, so any other layout keeps its own.
    if [[ -z "$current" && "$(get kb_layout)" == us && -z "$(get kb_variant)" ]]; then
      set_keymap "$keymap"
    fi
    ;;
  unlock)
    if [[ "$current" == */ignore-caps.xkb ]]; then set_keymap ""; fi
    ;;
  *)
    echo "usage: keymap.sh lock|unlock" >&2
    exit 2
    ;;
esac
