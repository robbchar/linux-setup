#!/usr/bin/env bash
# linux-setup installer. Safe to re-run: each step checks before it changes anything.
#
#   bash install.sh                  run every step
#   bash install.sh --dry-run        show what would change, change nothing
#   bash install.sh --only dotfiles  run only the named steps (comma-separated)
#   bash install.sh --list           list the steps
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export REPO_DIR
# shellcheck source=lib/common.sh
source "$REPO_DIR/lib/common.sh"

# Layers: shared/ works on any distro; omarchy/ holds only what differs from
# Omarchy's defaults, so it runs only on Omarchy.
if is_omarchy; then LAYERS="shared omarchy"; else LAYERS="shared"; fi
export LAYERS

step_name()  { local n="${1##*/}"; n="${n%.sh}"; echo "${n#*-}"; }
step_desc()  { sed -n 's/^# Step: [^ ]* — //p' "$1" | head -1; }
step_layer() { local d="${1%/steps/*}"; echo "${d##*/}"; }

# Every step of the active layers, ordered by its NN- prefix across layers.
steps=()
for layer in $LAYERS; do
  for f in "$REPO_DIR/$layer"/steps/*.sh; do [[ -e "$f" ]] && steps+=("$f"); done
done
mapfile -t steps < <(for f in "${steps[@]}"; do printf '%s\t%s\n' "${f##*/}" "$f"; done | sort -t$'\t' -k1,1 | cut -f2)

declare -A seen=()
for f in "${steps[@]}"; do
  name="$(step_name "$f")"
  [[ -z "${seen[$name]:-}" ]] || die "two steps are named '$name' (${seen[$name]} and $(step_layer "$f")); rename one"
  seen[$name]="$(step_layer "$f")"
done

only=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    -n|--dry-run) export DRY_RUN=1 ;;
    --only) only="${2:?--only needs a comma-separated list of steps}"; shift ;;
    --list)
      for f in "${steps[@]}"; do
        printf '  %-10s %-8s %s\n' "$(step_name "$f")" "$(step_layer "$f")" "$(step_desc "$f")"
      done
      [[ "$LAYERS" == *omarchy* ]] || echo "  (not on Omarchy: the omarchy layer's steps are skipped)"
      exit 0 ;;
    -h|--help) sed -n '2,7p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) die "unknown option: $1 (try --help)" ;;
  esac
  shift
done

# --- preflight -------------------------------------------------------------
[[ $EUID -ne 0 ]] || die "run this as your normal user; steps ask for your password when they need it"

# shellcheck disable=SC1091
. /etc/os-release
if [[ "$LAYERS" == *omarchy* ]]; then
  log "linux-setup on Omarchy $(omarchy version 2>/dev/null || echo '?')$([[ $DRY_RUN == 1 ]] && echo ' (dry run: nothing will change)')"
else
  log "linux-setup on ${PRETTY_NAME:-unknown}$([[ $DRY_RUN == 1 ]] && echo ' (dry run: nothing will change)')"
  warn "this isn't Omarchy, so only the shared layer runs (dotfiles, ai-tools)"
fi

if [[ -n "$only" ]]; then
  for want in ${only//,/ }; do
    [[ -n "${seen[$want]:-}" ]] || die "no step named '$want' (see --list)"
  done
fi

# --- steps ------------------------------------------------------------------
for f in "${steps[@]}"; do
  name="$(step_name "$f")"
  if [[ -n "$only" && ",$only," != *",$name,"* ]]; then continue; fi
  log "$name: $(step_desc "$f")"
  bash "$f" || die "step '$name' failed. Fix it and re-run; finished steps will just be skipped."
done

log "Done."
if [[ "$DRY_RUN" != 1 ]]; then
  cat <<'EOF'

  Open a new terminal (or run `exec bash`) to load the shell config.
  Super+K lists every key binding.
EOF
fi
