# linux-setup

My personal layer on top of [Omarchy](https://omarchy.org/) (Arch + Hyprland).
Omarchy brings the desktop, bar, launcher, notifications, themes and most
apps; this repo adds my shell and git config, a few extra packages, and the
settings where I differ from Omarchy's defaults. One script takes a fresh
Omarchy install to my setup.

My AI tool config (Claude Code, Codex) is not here. It's in
[ai-tools](https://github.com/robbchar/ai-tools), which the installer clones
and links.

```bash
bash install.sh --dry-run   # see what it would change
bash install.sh             # do it (safe to re-run any time)
bash install.sh --list      # list the steps
bash install.sh --only dotfiles,ai-tools
```

The old Ubuntu + Sway version of this repo is at the `ubuntu-sway` tag.

## What it adds to Omarchy

| Piece | What | Where |
|---|---|---|
| Shell | My aliases, functions, 1M-line shared history, `wt`/`dev` worktree tools, layered on Omarchy's bash | `shared/home/.config/bash/` |
| Git | Global config and ignores (rebase autostash, rerere, histogram diffs, `git bd`) | `shared/home/.config/git/` |
| AI tools | Clones my ai-tools repo and runs its installer | `shared/steps/40-ai-tools.sh` |
| Mouse | Slower pointer (`sensitivity = -0.3`) | `omarchy/home/.config/hypr/input.lua` |
| Terminal | In foot, selecting text copies it and right-click pastes (Alt+right-click extends a selection) | `omarchy/home/.config/foot/linux-setup.ini`, `omarchy/steps/62-foot.sh` |
| Bar clock | 12-hour with AM/PM | `omarchy/steps/60-settings.sh` |
| Screensaver | Matrix rain, sized to fill both monitors; locks after 15 idle minutes | `omarchy/home/.config/bash/screensaver.sh`, `omarchy/steps/65-screensaver.sh`, `60-settings.sh` |
| Update reminder | Fridays 4pm, a notification when updates are pending; click it to run `omarchy update` | `omarchy/home/.config/systemd/user/`, `omarchy/home/.local/bin/update-reminder`, `omarchy/steps/70-timers.sh` |
| Keys | Super+Tab / Super+Shift+Tab switch tabs in a tab group (next/previous workspace elsewhere) | `omarchy/home/.config/hypr/bindings.lua` |
| Login apps | Opens your apps on set monitors, workspaces and tiles at login; Super+Shift+R reopens closed ones and moves the rest back in place, and shows their workspaces | `omarchy/home/.config/hypr/autostart.lua` (list), `login-layout.lua` |
| iPhone messages | BlueFerry over Bluetooth, with a bar widget; pair the phone by hand from the widget, then re-run the step so its sound doesn't move to this computer | `omarchy/steps/55-blueferry.sh`, `omarchy/wireplumber/` |
| News | Headlines from chosen outlets, Bluesky trends and links from people you follow, in a bar widget; edit `outlets.json` to change outlets, and run `python3 ~/.config/omarchy/plugins/robbchar.news/news.py --login` by hand once for your Following feed | `omarchy/plugins/robbchar.news/`, `omarchy/steps/56-news.sh` |
| Lock screen | Ignores Caps Lock while locked, since Omarchy's lock screen doesn't show it (US layout only) | `omarchy/plugins/robbchar.lock-caps/`, `omarchy/steps/57-lock-caps.sh` |
| Apps | VS Code, TIDAL Hi-Fi, Linear (web app), Yarn (via corepack), tree, pv, progress, shellcheck | `omarchy/packages/`, `omarchy/steps/50-apps.sh` |

Everything else is Omarchy's default: foot as the terminal, Chrome, Obsidian,
Claude Desktop, Discord as a web app, the theme (pick one in Omarchy's menu),
starship, the editor (`omarchy default editor`).

## How it works

- **Two layers.** `shared/` works on any Linux. `omarchy/` holds only what
  differs from Omarchy's defaults and runs only on Omarchy.
- **`install.sh`** runs the `steps/` of each active layer in their number
  order. Every step checks before it changes anything, so re-running only does
  what's missing. `--dry-run` prints the commands instead of running them.
- **`<layer>/home/`** mirrors your home folder. Each file is symlinked to the
  same path under `~`, so `shared/home/.config/git/config` becomes
  `~/.config/git/config`. Because they're symlinks, editing either one edits
  the repo copy, and the change shows up in `git diff`. Anything that was
  already in the way (Omarchy's seeded copies of these files) is moved to
  `~/.dotfiles-backup/<timestamp>/`.
- **Packages** Omarchy doesn't install are listed in `omarchy/packages/pacman.txt`
  and `aur.txt`. Add a line and re-run.
- **Omarchy settings** that live in files Omarchy manages (like the bar's
  `shell.json`) are set with Omarchy's own commands in
  `omarchy/steps/60-settings.sh`, rather than by owning the whole file.
- **ai-tools** (`~/Projects/ai-tools`) is cloned once if missing, then its own
  `install.sh` links all AI config into place. Edit that config in that repo.
- **foot**: Omarchy's `~/.config/foot/foot.ini` stays as it is, plus an added
  `[main]` include at the end that loads our `linux-setup.ini`.
- **Bash**: Omarchy's `~/.bashrc` stays as it is, plus two added lines: one at
  the end that loads `~/.config/bash/init.sh`, and one above its interactive
  check that loads the screensaver setting. Put machine-specific or secret
  settings in `~/.config/bash/local.sh`, which isn't tracked.

### Pulling in changes

```bash
cd ~/Projects/linux-setup && git pull
bash install.sh      # installs anything new (asks for your password for packages)
```

Config edits apply right away because `home/` is symlinked. Hyprland and
Omarchy's shell reload on save; open a new terminal for bash changes.

## Learning the keys

Super+K lists every binding, searchable. Mouse, scroll and drag all work.
A few to start with:

| Keys | Does |
|---|---|
| Super+Enter | Terminal |
| Super+Alt+Space | App launcher |
| Super+Space | Omarchy menu (themes, settings, install apps) |
| Super+W or Super+Q | Close window |
| Super+Arrows | Move focus |
| Super+1…0 | Switch workspace |
| Super+Shift+1…0 | Send window to workspace |
| Super+Ctrl+Tab | Back to the previous workspace |
| Super+T | Float / tile the window |
| Super+drag / Super+right-drag | Move / resize a window with the mouse |
| Super+G | Turn the window into a tab group (press again to undo) |
| Super+Alt+Arrow | Move this window into the tab group in that direction |
| Super+Tab / Super+Shift+Tab | Next / previous tab in a group, otherwise next / previous workspace |
| Super+Ctrl+V | Clipboard history |
| Super+Escape | System menu (lock, log out, shut down) |

## Troubleshooting

- **Config error after editing `hypr/*.lua`:** `hyprctl configerrors`.
- **Undo a link:** delete the symlink in `~`, then restore the original from
  `~/.dotfiles-backup/` if you want it back.
- **`omarchy refresh ...` changed the repo:** a refresh copies Omarchy's
  default over the file, and for a linked file that means the repo copy. Check
  `git diff` and restore what you want with `git checkout -- <file>`.
- **A Claude hook or skill is missing:** check that `~/Projects/ai-tools`
  exists, then `bash install.sh --only ai-tools`.
