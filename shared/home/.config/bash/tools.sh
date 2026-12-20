# Tool integrations. Starship goes last because it takes over the prompt.
# Each one is skipped if the distro's own bash setup already started it
# (Omarchy's rc inits zoxide, fzf and starship, and activates mise).
# shellcheck shell=bash

# zoxide: `z proj` jumps to your most-used directory matching "proj".
if command -v zoxide >/dev/null && ! declare -F __zoxide_z >/dev/null; then
  eval "$(zoxide init bash)"
fi

# fzf: Ctrl+R fuzzy history, Ctrl+T insert a file path, Alt+C cd into a dir.
# Newer fzf can print its own bash setup; older releases ship a script instead.
if command -v fzf >/dev/null && ! declare -F __fzf_history__ >/dev/null; then
  if _ls_fzf="$(fzf --bash 2>/dev/null)"; then
    eval "$_ls_fzf"
  elif [[ -f /usr/share/fzf/key-bindings.bash ]]; then
    # shellcheck disable=SC1091
    . /usr/share/fzf/key-bindings.bash
  elif [[ -f /usr/share/doc/fzf/examples/key-bindings.bash ]]; then
    # shellcheck disable=SC1091
    . /usr/share/doc/fzf/examples/key-bindings.bash
  fi
  unset _ls_fzf
fi

if [[ -n "${STARSHIP_SHELL:-}" ]]; then
  :   # already set up
elif command -v starship >/dev/null; then
  eval "$(starship init bash)"
else
  # Fallback: the Windows Git Bash prompt. Green path, cyan (branch), then $.
  # git-prompt.sh lives in a different place on Arch and Debian/Ubuntu.
  for _ls_gp in /usr/share/git/completion/git-prompt.sh /usr/lib/git-core/git-sh-prompt; do
    # shellcheck disable=SC1090
    [[ -f "$_ls_gp" ]] && { . "$_ls_gp"; break; }
  done
  unset _ls_gp
  if declare -F __git_ps1 >/dev/null; then
    PS1='\[\e[32m\]\w\[\e[m\] \[\e[36m\]$(__git_ps1 "(%s)")\[\e[m\]\$ '
  else
    PS1='\[\e[32m\]\w\[\e[m\] \$ '
  fi
fi
