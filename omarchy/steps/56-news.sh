#!/usr/bin/env bash
# Step: news — headlines from chosen outlets and Bluesky trends, in the bar
set -euo pipefail
# shellcheck source=../../lib/common.sh
source "$REPO_DIR/lib/common.sh"

link_shell_plugin robbchar.news "the news widget"
if [[ "$PLUGIN_RESULT" == added ]]; then
  echo "  For links from people you follow: python3 ~/.config/omarchy/plugins/robbchar.news/news.py --login"
fi
