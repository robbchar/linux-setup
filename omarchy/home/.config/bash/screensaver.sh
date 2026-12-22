# Matrix rain as the screensaver. Omarchy has no setting for the effect, and its
# idle service calls omarchy-launch-screensaver from a non-interactive login
# shell, so ~/.bashrc loads this before its interactive check.
# shellcheck shell=bash

# One grid is shared by every monitor: 245 columns fill the landscape one, 108
# rows the portrait one (cells are 14x32 px). Later arguments win.
omarchy-launch-screensaver() {
  command omarchy-launch-screensaver --effect matrix --cols 245 --rows 108 "$@"
}
