#!/usr/bin/env bash
# Step: dotfiles — symlink each layer's home/ into ~ and hook bash up
set -euo pipefail
# shellcheck source=../../lib/common.sh
source "$REPO_DIR/lib/common.sh"

# Every *file* under <layer>/home/ is linked to the same path under ~, so
# shared/home/.config/git/config  ->  ~/.config/git/config
# Directories are created for real, which leaves room for untracked local files
# next to the tracked ones (e.g. ~/.config/bash/local.sh) and for files other
# tools keep there (Omarchy's skills in ~/.claude/skills).
# Anything already in the way is moved to ~/.dotfiles-backup/<timestamp>/.
# A path may live in only one layer; LAYERS comes from install.sh.

backup_root="$HOME/.dotfiles-backup/$(date +%Y%m%d-%H%M%S)"

# Collect every file first, so a path in two layers stops the step before
# anything changes.
declare -A owner=()
srcs=() dests=()
for layer in ${LAYERS:-shared}; do
  src_root="$REPO_DIR/$layer/home"
  [[ -d "$src_root" ]] || continue
  while IFS= read -r -d '' src; do
    rel="${src#"$src_root"/}"
    if [[ -n "${owner[$rel]:-}" ]]; then
      die "both ${owner[$rel]}/home and $layer/home have ~/$rel; keep it in one"
    fi
    owner[$rel]="$layer"
    srcs+=("$src")
    dests+=("$HOME/$rel")
  done < <(find "$src_root" -type f -print0 | sort -z)
done

already=0 hypr_linked=0
for i in "${!srcs[@]}"; do
  link_path "${srcs[$i]}" "${dests[$i]}" "$backup_root"
  if [[ "$LINK_RESULT" == already ]]; then
    already=$((already + 1))
  elif [[ "${dests[$i]}" == "$HOME/.config/hypr/"* ]]; then
    hypr_linked=1
  fi
done
[[ $already -gt 0 ]] && skip "$already files already linked"

# Hyprland reloads when a config file changes, but not when the file is
# swapped for a symlink, so reload once after linking a new one.
if [[ $hypr_linked == 1 ]] && have hyprctl && [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
  run hyprctl --quiet reload
  ok "reloaded Hyprland to pick up the new config"
fi

# Links into the repo whose file has since moved or gone.
prune_links "$REPO_DIR" 1 "$HOME"
prune_links "$REPO_DIR" 30 "$HOME/.config" "$HOME/.claude" "$HOME/.agents"

# One line at the end of ~/.bashrc loads our config; everything else lives in
# ~/.config/bash/. The distro's own ~/.bashrc (on Omarchy, its rc chain) runs first.
# shellcheck disable=SC2016  # single quotes on purpose: expands when .bashrc runs
append_once "$HOME/.bashrc" "# linux-setup" \
  '[ -f "$HOME/.config/bash/init.sh" ] && . "$HOME/.config/bash/init.sh"  # linux-setup'

exit 0
