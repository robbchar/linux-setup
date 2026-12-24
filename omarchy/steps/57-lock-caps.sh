#!/usr/bin/env bash
# Step: lock-caps — ignore Caps Lock while the screen is locked
set -euo pipefail
# shellcheck source=../../lib/common.sh
source "$REPO_DIR/lib/common.sh"

link_shell_plugin robbchar.lock-caps "the lock-caps widget"
