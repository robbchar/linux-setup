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
- **Omarchy's defaults unless there's a reason.** Kept from the Sway days only
  the slower pointer (`sensitivity = -0.3`; the libinput default felt far too
  fast, and the Sway days' -0.5 too slow) and the 12-hour bar clock. Dropped:
  click to focus (Omarchy focuses on mouse-over), the pinned Catppuccin theme
  (themes are picked in Omarchy now), and the slate blue background
  (backgrounds come with the theme).
- **Glassy bar (2026-12-21).** Omarchy's clear bar got lost against busy
  wallpapers, so `60-settings.sh` sets `omarchy bar background glassy`
  (blurred, theme background at 35%). `opaque` is the next step up if it's
  still hard to read; anything in between means cloning the bar plugin.
- **Login opens a fixed set of apps in fixed tiles**, like a PowerToys
  workspace: Slack, TimeKeeper, Linear and Discord in four equal rows on the
  left monitor's workspace 1, Chrome and Claude as tabs in one group on the
  right's workspace 3, and a foot terminal in the Quake console. Hyprland has
  no session restore. The list is in `hypr/autostart.lua`, edited by hand
  rather than saved from what's open, and only the login launch is placed;
  apps opened later open wherever you are. Apps start one at a time, each
  after the window it should split is focused, because a window opened in the
  background splits whatever is under the mouse. `window.class` fires before a
  window is shown, so only a mapped window finishes a step. Each split halves
  a tile, so equal rows come from the split order, not from resizing. A tab
  group is made by turning the first app's window into a group once it opens;
  the next app opens with it focused and joins (`group:auto_group`), so the
  console opens before the group rather than after it.
- **The login layout survives reloads.** Its first version never got past the
  first app at a real login (2026-12-20 to 12-21), though it worked when run
  from `hyprctl`. A reload starts a fresh Lua state, dropping the pending timer
  and window watch, and Omarchy's monitor watcher reloads at login when a
  monitor wakes without a mode: the likely cause, unconfirmed until a login
  logs a resume. Login now writes a marker in the Hyprland
  instance's runtime folder, and every config load that finds it carries on
  with the apps that have no window yet, waiting for (not relaunching) one
  launched just before the reload. Steps are logged to the journal
  (`journalctl --user -b -t linux-setup-login-layout`).
- **Super+Shift+R reopens login apps that have closed** (2026-12-22), after
  running out of memory closed Chrome, its web apps and Claude mid-session. It
  runs the login list for the apps with no window. The tile an app used to
  split may be gone, so it splits the tallest one left in its column, and the
  column is swapped back into the order listed in `autostart.lua`. Chrome joins
  the tab group if one is open.
- **Super+Shift+R also moves open login apps back** (2026-12-22), even ones
  moved on purpose: one "put my desktop back" key is easier to remember than
  two. It returns apps from other workspaces, re-tiles floating ones, takes
  left-column windows out of fullscreen, and regroups Chrome and Claude. If one
  of an app's windows is in place, its others stay put. The console is skipped,
  since any terminal has its window class. Tile sizes aren't evened out.
- **Super+Shift+R checks where tiles really are, and shows the login
  workspaces** (2026-12-23). Super+Shift+arrow swaps windows, even across
  monitors, and swapping with a tab group there breaks in Hyprland 0.57.2: the
  group still reports its old workspace but its tile is on the other monitor,
  so it can seem to disappear. The key now compares
  each tile with its monitor and sends a stuck window through another workspace
  and back. It finishes on the listed workspaces, even if you were on another
  one. To move a window to the other monitor, use Super+Shift+Ctrl+arrow.
- **iPhone messages through BlueFerry (2026-12-22)**, with its bar widget: it
  uses the phone over Bluetooth, so no Mac or Apple login, unlike BlueBubbles.
  Experimental, and it only has messages that arrive while connected. It isn't
  in the Arch repos or the AUR, so `55-blueferry.sh` pins a release and its
  checksums; `omarchy update` won't upgrade it, and a new Python minor version
  (3.15) needs a newer release. Its package runs `bluetoothd` with `-E -P hfp`.
- **This computer isn't a Bluetooth speaker (2026-12-23)**: once paired, the
  iPhone also saw it as one, and podcasts jumped here from the AirPods when the
  phone came back into range. `omarchy/wireplumber/no-bluetooth-speaker.conf`
  drops WirePlumber's `a2dp_sink` role, so no phone or tablet can play through
  this computer; playing to Bluetooth speakers still works. `blueferry audio
  phone` wasn't enough: it only closes the audio link after the phone has
  reconnected. The blueferry step links the file once the phone is paired,
  since pairing may need the role. To undo it, or before re-pairing, remove
  `~/.config/wireplumber/wireplumber.conf.d/no-bluetooth-speaker.conf` and run
  `systemctl --user restart wireplumber`. That restart can drop Bluetooth
  speakers until they're reconnected.
- **News in the bar (2026-12-23)**, as a small plugin of our own, since no
  Omarchy news widget turned up. Outlets' RSS feeds supply the articles and
  Bluesky's trends (site-wide) sit at the bottom; neither needs a login. Links
  from people you follow go on top, and are optional: `news.py --login` checks
  an app password and keeps it in the keyring, never in the repo. Following
  rather than Discover, because it's people already chosen, not an algorithm's
  picks. The trends
  endpoint is one Bluesky marks unspecced, so it may change; the outlets keep
  working without it. Each outlet gets at most 3 of the 20 stories. The plugin
  folder is linked whole by `56-news.sh`, because Omarchy refuses symlinks
  inside a plugin. The running shell keeps its copy of the QML, so run
  `omarchy restart shell` after editing it; `outlets.json` and `news.py` are
  read on every fetch.
- **Caps Lock is ignored on the lock screen (2026-12-24)**, because Omarchy's
  lock screen has no Caps Lock warning and no way to show the password. (The
  boot and login prompts do: Tab.) A plugin of our own that draws nothing loads
  a keymap where Caps Lock doesn't affect letters (Hyprland's `kb_file`) on
  lock, and unloads it on unlock.
  - Cloning the lock plugin to add a warning would have meant owning the lock
    code.
  - Turning the key off (`caps:none`) doesn't work: Hyprland keeps Caps Lock on
    through a keymap change, so locking with it on left no way to turn it off.
  - It's a bar widget because Omarchy tells only those, and whole bars, when
    the session locks. If it's taken off the bar, the lock screen goes back to
    Omarchy's behavior.
  - The keymap is plain US; with any other layout the plugin does nothing.
  - If the keymap ever stays loaded after unlocking, run `hyprctl reload`.
- **Matrix rain as the screensaver** (2026-12-22). Omarchy picks a random
  effect and has no setting to pin one, so a bash function in
  `~/.config/bash/screensaver.sh` adds the flags. The idle service and the menu
  both launch it with `bash -lc`, so `65-screensaver.sh` loads the function above
  `~/.bashrc`'s interactive check. Cloning the idle plugin would have meant
  owning the lock code too. If Omarchy changes how it launches the screensaver,
  random effects come back.
  - One character grid is shared by every monitor and centered on each, so the
    default (245x45, from the landscape one) left the portrait one mostly
    empty. `--cols 245 --rows 108` covers both, and the taller grid makes the
    rain denser. Change them if the monitors change.
  - The lock closes it and the monitors turn off seconds later, so
    `60-settings.sh` moves the lock from 5 idle minutes to 15.
  - Even denser needs ttfx's own options, which omacom/omarchy-screensaver#16
    would expose; #15 would give each monitor its own grid.
- **No Spotify.** Its Omarchy web app and Super+Shift+M binding are removed.
- **Super+Tab switches tabs in a tab group** (Super+G), and still goes to the
  next workspace everywhere else; Super+Shift+Tab mirrors it. That replaces
  Omarchy's plain next/previous workspace on those keys. Its own group keys
  (Super+Alt+Tab, Super+Ctrl+Left/Right) still work too.
- **foot as the terminal**, Omarchy's default, instead of kitty. That loses
  kitty's Ctrl+C copy-or-interrupt; copy and paste are Ctrl+Shift+C/V.
- **Selecting copies and right-click pastes in foot** (2026-12-28), as on other
  computers. Every selection replaces the clipboard; Super+Ctrl+V has the
  history. foot has no "copy on Enter only if text is selected", so that wasn't
  an option. The settings are in our own `linux-setup.ini`, included from
  `foot.ini`, because Omarchy's font and text-size commands edit `foot.ini`.
  `omarchy refresh` of `foot.ini` drops the include; `--only foot` adds it back.
- **Omarchy's starship.toml and EDITOR.** env.sh only sets EDITOR when
  nothing has, so `omarchy default editor` picks it.
- **Global agent rules in `~/.agents/AGENTS.md`.** Omarchy links
  `~/.claude/CLAUDE.md` (and the other agents' equivalents) to it, so one
  file covers every agent.
- **ai-tools owns all AI config** (2026-12-28). AGENTS.md, settings.json,
  agents, commands, skills, hooks, mods and statuslines live in
  github.com/robbchar/ai-tools; the ai-tools step clones it to
  `~/Projects/ai-tools` and runs its `install.sh`. Before this, the personal
  half lived here, which made it unclear where a file belonged.
- **herdr's SessionStart hook is in ai-tools' settings.json**, copied from the
  settings.json Omarchy/herdr created, so herdr's agent state keeps working.
- **Projects live in `~/Projects`** (wt.py, `additionalDirectories`, and the
  Windows import scripts all use it).
- **Node from Arch's `nodejs`, Yarn through corepack.** Node 25+ no longer
  bundles corepack, so it's its own package. Arch's `yarn` package is the 1.x
  line, so corepack provides the latest. Pinned versions come from mise
  (Omarchy's version manager), configured in `omarchy/home/.config/mise/`:
  it reads `.nvmrc` for Node (elevate/ui pins 22) and pins Terraform to 1.17
  globally (infrastructure's state was written by 1.17; Arch ships older).
  Python versions come from uv, which reads `.python-version` itself. Not fnm.
- **Cloud CLIs from Arch's repo:** `aws-cli-v2` and `google-cloud-cli`, for
  infrastructure.
- **Firebase CLI from mise** (`firebase`, pinned to 16.x): Firebase's standalone
  binary, no sudo. `npm install -g` would write to `/usr` or tie it to one Node
  version. Its Firestore emulator needs Java, which isn't installed.
- **Apps:** VS Code through Omarchy's curated installer; TIDAL Hi-Fi from the
  AUR (`tidal-hifi-bin`, for High/Max quality); Discord as Omarchy's web app,
  and Linear as one the apps step installs. No Flatpak.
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
- **Claude Code config is split public/private.** Shareable parts live in
  ai-tools. The `you` and `linear-issues` skills (personal and client details),
  project memories, and the Context7 key never enter a public repo:
  `shared/scripts/import-windows-claude.sh` copies them from the Windows drive.
  Memories map `C:\Users\Admin\Projects\<name>` to `~/Projects/<name>`.
  Dropped from settings: Windows-path permissions, the `term-here` plugin dir.
  Code-tab session presets come over with `shared/scripts/import-windows-presets.sh`,
  run with Claude Desktop quit (it rewrites that file while open).
  The 2026-12-21 move from WSL used a stage.sh handoff folder instead
  (`~/omarchy-handoff`). Newer rules and hooks in it were ported (now in
  ai-tools), not untarred over `~`. Memory was copied one way: the Windows copy is
  a frozen backup, with no shared symlink.
- **The Windows drive mounts read/write at `/mnt/windows`** (2026-12-21), so
  Obsidian on both systems opens the same vaults in place, and TimeKeeper's
  hand-off copies its data there. The line lives in `/etc/fstab`, not in a step:
  `UUID=8CF24643F246322E  /mnt/windows  ntfs-3g  uid=1000,gid=1000,dmask=0022,fmask=0133,windows_names,norecover,nofail,x-systemd.automount,x-systemd.before=user@1000.service  0  0`
  - ntfs-3g, not the kernel's ntfs3: it forces a read-only mount when Windows
    is hibernated. `norecover` refuses a drive Windows didn't close properly,
    `windows_names` refuses names Windows can't open, and
    `x-systemd.before=user@1000.service` keeps it mounted until TimeKeeper's
    logout copy is done.
  - Windows needs Fast Startup off, and must be shut down, never slept, before
    switching. Updates can turn Fast Startup back on; saves failing on Omarchy
    and `findmnt -no OPTIONS /mnt/windows` showing `ro` mean that.
  - If Omarchy goes off without shutting down while the drive is mounted, the
    drive is left dirty and won't mount. Boot Windows once to repair it.
  - ntfs-3g can't open OneDrive folders: they keep a cloud reparse tag even
    when signed out. So the vaults live outside OneDrive, in
    `C:\Users\Admin\Obsidian\`.
  - The line it replaced used ntfs3:
    `uid=1000,gid=1000,windows_names,nofail,x-systemd.before=user@1000.service`.
- **Updates: weekly, by hand, at a stopping point** (2026-12-21). Always
  `omarchy update`: Arch doesn't support partial upgrades, so it's everything
  or nothing. It snapshots first (keeps 5), prunes the package cache and
  reviews orphans, so there's no extra housekeeping to schedule. Packages come
  from Omarchy's tested mirror snapshot, not straight from Arch.
  - The bar's update icon only lights for new Omarchy releases after the first
    update, so `update-reminder.timer` covers the rest: Fridays at 4pm (or the
    next login if missed) it sends a notification when `checkupdates` finds
    anything, saying whether a kernel is in it. Clicking it runs the update,
    the same as the bar icon. `update-reminder` runs the check by hand.
  - Not unattended: `omarchy update -y` still needs sudo, restarts Chrome and
    ends with a reboot prompt.
- **Claude Desktop is told to use the keyring** (2026-12-21). It only picks
  gnome-keyring by itself on desktops it recognizes, not Hyprland, so it asked
  to authorize this computer after every restart.
  `~/.config/claude-desktop-flags.conf`, read by the package's launcher, passes
  `--password-store=gnome-libsecret`. `[safeStorage] isEncryptionAvailable=false`
  in `~/.config/Claude/logs/main.log` means it isn't being used.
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

- Pasted text in the terminal sometimes shows `^[[200~` and `^[[201~`. Those are
  bracketed-paste markers: a program turned the mode on and the one reading the
  paste doesn't handle it. Not yet known which program; note it next time.
- Keyboard hints for clicking in GUI apps (links in Claude Desktop):
  wl-kbptr or warpd, now under Hyprland.
- Claude Desktop's Quick Entry hotkey needs the GlobalShortcuts portal. Sway's
  portal lacked it; Hyprland's portal has it, so try it again.
- term-here mod: has a Linux launcher now, but ai-tools' settings.json doesn't
  load it. Decide whether to.
- seasonal-theme shows a `WSL`/`WIN` badge; check what it shows on native Linux.
- `settings.json`'s `autoMode.environment` describes the
  sarahs-old-photos-uploader repo but sits in the global settings; it probably
  belongs in that project's settings.
- Settled by Omarchy: Node version manager (Arch's nodejs, mise if needed),
  clipboard history (Super+Ctrl+V), wallpaper (theme backgrounds),
  idle-inhibit for video (`omarchy toggle idle stay-awake`; Super+Ctrl+I only
  toggles locking on idle), Bluetooth (Super+Ctrl+B).
