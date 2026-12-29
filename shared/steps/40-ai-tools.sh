#!/usr/bin/env bash
# Step: ai-tools — clone the ai-tools repo and run its installer, which links all AI config
set -euo pipefail
# shellcheck source=../../lib/common.sh
source "$REPO_DIR/lib/common.sh"

# ai-tools (github.com/robbchar/ai-tools) is the one home of everything that
# configures an AI tool: AGENTS.md, Claude settings, agents, commands, skills,
# hooks, mods. Its install.sh decides what gets linked where. It's a working
# repo, so it's cloned once and never pulled from here.

default_dir="$HOME/Projects/ai-tools"
dir="${AI_TOOLS_DIR:-$default_dir}"

if [[ -d "$dir/.git" ]]; then
  skip "ai-tools already cloned at $dir"
elif [[ -e "$dir" ]]; then
  die "$dir exists but isn't a git checkout; move it, or point AI_TOOLS_DIR somewhere else"
else
  run git clone https://github.com/robbchar/ai-tools.git "$dir"
  ok "cloned ai-tools into $dir"
fi
[[ "$dir" == "$default_dir" ]] ||
  warn "ai-tools' settings.json loads its mods from $default_dir; update CLAUDE_CODE_PLUGIN_DIRS there to match"

if [[ ! -d "$dir" ]]; then
  skip "(dry run) its installer runs once it's cloned"
elif [[ "$DRY_RUN" == 1 ]]; then
  bash "$dir/install.sh" --dry-run
else
  bash "$dir/install.sh"
fi
