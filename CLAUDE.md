# CLAUDE.md

Context for Claude sessions working in this repo.

## What this is

Robb's desktop as code, on top of [Omarchy](https://omarchy.org/) (Arch +
Hyprland). Omarchy provides the desktop, bar, launcher, notifications, themes,
fonts and most apps. This repo is a thin personal layer over its defaults:
shell and git config, a few extra packages, and the handful of settings that
differ. `install.sh` takes a fresh Omarchy install to
the full setup. Read `README.md` for layout and `NOTES.md` for decisions, the
wishlist and open questions. The old Ubuntu + Sway setup is at tag `ubuntu-sway`.

## What doesn't belong here

**No AI tool config.** Everything that configures or extends Claude Code, Codex
or another agent lives in **ai-tools** (`~/Projects/ai-tools`): the global
`AGENTS.md`, `settings.json`, agents, commands, skills, hooks, mods and
statuslines. The ai-tools step here only clones that repo and runs its
`install.sh`. To change any of it, edit it there.

**Which repo?** If the file would still matter with no AI tool installed, it goes
here. If it would still matter on another OS running Claude Code or Codex, it
goes in ai-tools. Installing and launching the Claude desktop app is desktop
setup, so its flags, autostart and window placement stay here, and so do the
`wt` and `dev` shell functions, though the `wt.py` they call is in ai-tools.

## Who you're working with

- Experienced developer (25+ years, frontend-heavy: JS/TS/React). Skip basics,
  but explain Linux-desktop specifics; he's coming from Windows + WSL2.
- New to tiling window managers. Learning Omarchy's keys gradually, and the
  mouse should always keep working. Super+K lists every binding, so new
  bindings need descriptions (rule 6).

## Hardware

- Ryzen 9 5900XT, ASUS PRIME X570-PRO, NVIDIA RTX 3070 Ti
- Runs NVIDIA's proprietary driver. Omarchy configures Hyprland for it
  (`/usr/share/omarchy/default/hypr/nvidia.lua`); check what it already sets
  before adding NVIDIA env vars.

## Layout

```
install.sh            runs the steps of each active layer in NN order; --dry-run, --only, --list
lib/common.sh         helpers: run (dry-run aware), ok/skip/warn/die, is_omarchy, link_path, prune_links, append_once, write_root_file, link_shell_plugin
shared/               works on any Linux
  home/               mirrors ~; every file is symlinked to the same path under ~
  steps/NN-name.sh    dotfiles, ai-tools
  scripts/            one-off Windows import scripts
omarchy/              only what differs from Omarchy's defaults (runs only on Omarchy)
  home/               mirrors ~, same as shared/home
  packages/pacman.txt Arch packages Omarchy doesn't install
  packages/aur.txt    AUR packages
  plugins/            our own Omarchy shell plugins, each folder linked whole by its step
  wireplumber/        audio config that a step links only when it applies
  steps/NN-name.sh    packages, apps, settings
```

Each step's second line is `# Step: name — description`. Step names are
unique across layers, and a path under `~` lives in only one layer's `home/`.

Omarchy itself:
- Its files are in `/usr/share/omarchy` (read-only, owned by the package).
  `~/.config` holds the user overrides it seeds, loaded after its defaults.
- `omarchy commands` lists its CLI; `omarchy <group> --help` for one group.
- The `omarchy` skill covers customizing it.

## Rules

1. **Change config by editing files in this repo**, never by writing into `~`
   directly. Files under `<layer>/home/` are symlinked, so repo edits apply
   immediately. New files go in `shared/home/` if they'd work on any distro,
   `omarchy/home/` if they only make sense on Omarchy; link them with
   `bash install.sh --only dotfiles`. Only take over a file Omarchy seeds
   (like `~/.config/hypr/*.lua`) once we change it, and keep only our
   overrides in it. When Omarchy has a command for a setting
   (`omarchy bar set`, `omarchy theme set`, ...), call it from a step in
   `omarchy/steps/` instead of owning the whole file.
2. **Ask before**:
   - any `sudo` or `pkexec` command
   - `omarchy pkg add`/`drop`, `omarchy install`/`remove`
   - `omarchy refresh` or `omarchy reinstall`. These back up and overwrite
     config, and they write through our symlinks into the repo.
   - `omarchy update`, `pacman -Syu` or `yay -Syu`
   - removing packages
   - editing anything outside this repo

   Never edit `/usr/share/omarchy`.
3. **Keep steps idempotent.** Check before changing (`omarchy pkg missing`,
   `omarchy bar get`, `have`), route every change through `run` (so
   `--dry-run` stays honest), and make re-runs no-ops. A function whose last
   command is `[[ ... ]] && x` returns 1 under `set -e`; use `if` there.
4. **Invoke scripts with `bash path/to/script.sh`.** Don't rely on the
   executable bit; this repo was started on Windows and git may not record it.
5. **LF line endings only** (enforced by `.gitattributes`).
6. **Every new Hyprland binding gets a description.** `o.bind`/`o.rebind` in
   `hypr/bindings.lua` take one as their second argument, and that's what
   Super+K shows. Check `omarchy menu keybindings --print` first, and don't
   silently replace an existing binding; say what a rebind replaces.
7. **New packages go in `omarchy/packages/pacman.txt`** (or `aur.txt`) with a
   short comment if their purpose isn't obvious. Prefer a curated
   `omarchy install ...` (called from `omarchy/steps/50-apps.sh`) when one
   exists.
8. **No secrets in the repo.** Machine-specific settings go in
   `~/.config/bash/local.sh` (untracked).
9. **No hardcoded colors.** Omarchy's theme system colors everything; pick
   the theme in Omarchy, not in this repo. Where an app needs theme colors,
   include Omarchy's generated theme file instead of copying values.
10. When a decision gets made or a wishlist item lands, update `NOTES.md`.

## Checking your work

```bash
bash -n install.sh lib/*.sh shared/steps/*.sh omarchy/steps/*.sh shared/scripts/*.sh   # syntax
shellcheck install.sh lib/*.sh shared/steps/*.sh omarchy/steps/*.sh shared/scripts/*.sh
python3 -m unittest discover tests           # our shell plugins
bash install.sh --dry-run                    # what would change
hyprctl reload && hyprctl configerrors       # after editing hypr/*.lua
omarchy menu keybindings --print             # check the key list
```

Apply changes live:

- Hyprland: reloads on save (still run `hyprctl configerrors`)
- Omarchy shell (`shell.json`): reloads on save
- foot: new windows pick up config changes, or `omarchy restart terminal`
- Bash: `exec bash`
- systemd user units: `systemctl --user daemon-reload`, then restart the timer

## Commits

Small and focused. The message says what changed and why
(e.g. "omarchy: 12-hour bar clock"). Commit after each working change so the
history shows how the setup evolved.
