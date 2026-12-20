# Notes

## Wishlist: the things that would make it click

Add to this as you notice them while using it. These drive what gets built next.

- [ ]

## Decisions

- **Moved to Omarchy (2026-12-20).** Arch + Hyprland, set up by Omarchy, in
  place of Ubuntu + Sway. The repo stopped being a port of the old setup and
  became a thin personal layer: `shared/` (any distro) and `omarchy/` (only
  what differs from Omarchy's defaults). The Ubuntu + Sway version is at tag
  `ubuntu-sway`.
- **Omarchy's defaults unless there's a reason.** Kept from the Sway days
  only the slower pointer (`sensitivity = -0.5`; the libinput default felt far
  too fast) and the 12-hour bar clock. Dropped: click to focus (Omarchy
  focuses on mouse-over), the pinned Catppuccin theme (themes are picked in
  Omarchy now), and the slate blue background (backgrounds come with the theme).
- **Login opens a fixed set of apps in fixed tiles**, like a PowerToys
  workspace: Spotify, Discord, TimeKeeper and Slack in four rows on the left
  monitor's workspace 1, Claude and Chrome side by side on the right's
  workspace 3, and a foot terminal in the Quake console. Hyprland has no
  session restore. The list is in `hypr/autostart.lua`, edited by hand rather
  than saved from what's open, and only the login launch is placed; apps
  opened later open wherever you are. Apps start one at a time, each after the
  window it should split is focused, because a window opened in the
  background splits whatever is under the mouse. `window.class` fires before
  a window is shown, so only a mapped window finishes a step.
- **Super+Tab switches tabs in a tab group** (Super+G), and still goes to the
  next workspace everywhere else; Super+Shift+Tab mirrors it. That replaces
  Omarchy's plain next/previous workspace on those keys. Its own group keys
  (Super+Alt+Tab, Super+Ctrl+Left/Right) still work too.
- **foot as the terminal**, Omarchy's default, instead of kitty. That loses
  kitty's Ctrl+C copy-or-interrupt; copy and paste are Ctrl+Shift+C/V.
- **Omarchy's starship.toml and EDITOR.** env.sh only sets EDITOR when
  nothing has, so `omarchy default editor` picks it.
- **Global agent rules in `~/.agents/AGENTS.md`.** Omarchy links
  `~/.claude/CLAUDE.md` (and the other agents' equivalents) to it, so one
  file covers every agent.
- **ai-tools owns the Claude tooling.** Agents, skills, the approval hook and
  the mods live in github.com/robbchar/ai-tools; the ai-tools step clones it
  to `~/Projects/ai-tools` and links them in. This repo keeps the personal
  parts: AGENTS.md, settings.json, commands, its own skills, statusline and
  logging hooks. term-here isn't linked: it only launches Windows terminals.
- **herdr's SessionStart hook is in our settings.json**, copied from the
  settings.json Omarchy/herdr created, so herdr's agent state keeps working.
- **Projects live in `~/Projects`** (wt.py, `additionalDirectories`, and the
  Windows import scripts all use it).
- **Node from Arch's `nodejs`, Yarn through corepack.** Node 25+ no longer
  bundles corepack, so it's its own package. Arch's `yarn` package is the 1.x
  line, so corepack provides the latest. mise (Omarchy's version manager) is
  there if a project pins a Node version.
- **Apps:** VS Code through Omarchy's curated installer; TIDAL Hi-Fi from the
  AUR (`tidal-hifi-bin`, for High/Max quality); Discord as Omarchy's web app.
  No Flatpak.
- **Settings in files Omarchy manages are changed with its commands**
  (`omarchy bar set ...`), not by owning the whole file.
- **Git config lives in `shared/home/.config/git/`**, carried over from the
  Windows Git Bash setup (rebase autostash/autosquash, rerere, histogram
  diffs, the `git bd` alias). It replaces Omarchy's seeded one; Omarchy's
  `pull.rebase = true` and `co/br/ci/st` aliases weren't adopted.
- **npm install scripts are off** via `npm_config_ignore_scripts` in env.sh,
  not `~/.npmrc`, because npm writes auth tokens into that file.
- **`wt` and `dev` came over from Windows** as `wt.py` plus bash functions in
  `worktree.sh`. The only real change is the liveness check: `/proc/<pid>/stat`
  instead of Win32 OpenProcess, and the roster's `procStart` must match the
  process start time there, so a recycled pid doesn't count as a live session.
  They coexist with Omarchy's own `ga`/`gd` worktree functions.
- **Claude Code config is split public/private.** Shareable parts live in the
  repo. The `you` and `linear-issues` skills (personal and client details),
  project memories, and the Context7 key never enter this public repo:
  `shared/scripts/import-windows-claude.sh` copies them from the Windows drive.
  Memories map `C:\Users\Admin\Projects\<name>` to `~/Projects/<name>`.
  Dropped from settings: Windows-path permissions, the `term-here` plugin dir.
  Code-tab session presets come over with `shared/scripts/import-windows-presets.sh`,
  run with Claude Desktop quit (it rewrites that file while open).
- **No `cmd | grep -q` under pipefail.** grep -q exits on the first match, the
  writer dies of SIGPIPE (141) and the check fails. Capture the output and
  test it with `[[ ]]` instead.

### Ubuntu + Sway era (tag `ubuntu-sway`)

Kept for the record; none of this applies on Omarchy.

- Ubuntu LTS was the base (supported by the Claude desktop app, biggest
  community); Sway over Hyprland for stability in Ubuntu's repos.
- install.sh enabled universe itself and bootstrapped curl/gnupg, because the
  live USB shipped with only main + restricted.
- The Ventoy live USB logged straight into Sway (no password, so no GDM gear
  menu), and live detection checked `/casper/` and the `/cow` overlay as well
  as `boot=casper`.
- kitty with Windows-style Ctrl+C/V, Catppuccin Mocha in five configs, a
  slate blue (`#424e75`) background, plain-text Waybar labels, autotiling,
  click to focus.

## Open questions / ideas

- Timekeeper app: needs a Linux build target.
- Keyboard hints for clicking in GUI apps (links in Claude Desktop):
  wl-kbptr or warpd, now under Hyprland.
- Claude Desktop's Quick Entry hotkey needs the GlobalShortcuts portal. Sway's
  portal lacked it; Hyprland's portal has it, so try it again.
- term-here mod: needs a Linux launcher (foot, or `xdg-terminal-exec`) in
  ai-tools before it's worth linking.
- seasonal-theme shows a `WSL`/`WIN` badge; check what it shows on native Linux.
- `settings.json`'s `autoMode.environment` describes the
  sarahs-old-photos-uploader repo but sits in the global settings; it probably
  belongs in that project's settings.
- Settled by Omarchy: Node version manager (Arch's nodejs, mise if needed),
  clipboard history (Super+Ctrl+V), wallpaper (theme backgrounds),
  idle-inhibit for video (`omarchy toggle idle stay-awake`; Super+Ctrl+I only
  toggles locking on idle), Bluetooth (Super+Ctrl+B).
