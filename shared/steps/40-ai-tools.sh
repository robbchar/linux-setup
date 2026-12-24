#!/usr/bin/env bash
# Step: ai-tools — clone the ai-tools repo and link its Claude agents, skills and hook (and Codex wrappers)
set -euo pipefail
# shellcheck source=../../lib/common.sh
source "$REPO_DIR/lib/common.sh"

# ai-tools (github.com/robbchar/ai-tools) is the one home of the Claude
# agents, skills, hooks and mods; this step links them into place. It's a
# working repo, so it's cloned once and never pulled from here.
#   ~/.claude/agents/<name>.md        <- claude/agents/*.md
#   ~/.claude/skills/<name>           <- claude/skills/<name>/  (whole folder)
#   ~/.claude/hooks/smart_approver.py <- claude/hooks/PreToolsUse/smart_approver.py
#   ~/.codex/skills/<name>            <- codex/skills/<name>/   (whole folder)
# The seasonal-theme mod is loaded by path: CLAUDE_CODE_PLUGIN_DIRS in
# shared/home/.claude/settings.json, which expects the default location below.

default_dir="$HOME/Projects/ai-tools"
dir="${AI_TOOLS_DIR:-$default_dir}"
backup_root="$HOME/.dotfiles-backup/$(date +%Y%m%d-%H%M%S)"

if [[ -d "$dir/.git" ]]; then
  skip "ai-tools already cloned at $dir"
elif [[ -e "$dir" ]]; then
  die "$dir exists but isn't a git checkout; move it, or point AI_TOOLS_DIR somewhere else"
else
  run git clone https://github.com/robbchar/ai-tools.git "$dir"
  ok "cloned ai-tools into $dir"
fi
[[ "$dir" == "$default_dir" ]] ||
  warn "settings.json loads the seasonal-theme mod from $default_dir; update CLAUDE_CODE_PLUGIN_DIRS there to match"

if [[ ! -d "$dir" ]]; then
  skip "(dry run) its agents, skills and hook get linked once it's cloned"
  exit 0
fi

already=0
# link_each DEST_DIR SRC...   Links each SRC (file or folder) into DEST_DIR under its own name.
link_each() {
  local dest_dir="$1" src
  shift
  for src in "$@"; do
    [[ -e "$src" ]] || continue
    src="${src%/}"
    link_path "$src" "$dest_dir/${src##*/}" "$backup_root"
    if [[ "$LINK_RESULT" == already ]]; then already=$((already + 1)); fi
  done
}

link_each "$HOME/.claude/agents" "$dir"/claude/agents/*.md
link_each "$HOME/.claude/skills" "$dir"/claude/skills/*/
link_each "$HOME/.claude/hooks" "$dir"/claude/hooks/PreToolsUse/smart_approver.py
link_each "$HOME/.codex/skills" "$dir"/codex/skills/*/
[[ $already -gt 0 ]] && skip "$already ai-tools links already in place"

# Links left behind when something moves or leaves ai-tools.
prune_links "$dir" 1 "$HOME/.claude/agents" "$HOME/.claude/skills" "$HOME/.claude/hooks" "$HOME/.codex/skills"

exit 0
