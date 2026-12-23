#!/usr/bin/env bash
# Step: news — headlines from chosen outlets and Bluesky trends, in the bar
set -euo pipefail
# shellcheck source=../../lib/common.sh
source "$REPO_DIR/lib/common.sh"

plugin_id=robbchar.news

# The folder is linked whole: Omarchy refuses a plugin with symlinks inside it,
# which is what the dotfiles step would make.
link_path "$REPO_DIR/omarchy/plugins/$plugin_id" "$HOME/.config/omarchy/plugins/$plugin_id" \
  "$HOME/.dotfiles-backup/$(date +%Y%m%d-%H%M%S)"
if [[ "$LINK_RESULT" == already ]]; then
  skip "news widget already linked"
else
  run omarchy-shell shell rescanPlugins
  # The shell scans in the background, and can't enable a plugin it hasn't found.
  if [[ "$DRY_RUN" != 1 ]]; then
    for _ in {1..20}; do
      if omarchy plugin list | grep -qF "$plugin_id"; then break; fi
      sleep 0.25
    done
  fi
fi

if jq -e --arg id "$plugin_id" '[.bar.layout[]?[]?.id] | index($id) != null' \
  "$HOME/.config/omarchy/shell.json" >/dev/null 2>&1; then
  skip "news widget already on the bar"
else
  run omarchy plugin enable "$plugin_id" --section right
  ok "added the news widget to the bar"
  echo "  For links from people you follow: python3 ~/.config/omarchy/plugins/$plugin_id/news.py --login"
fi
