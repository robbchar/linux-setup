-- Apps that open at login, each on its own monitor and workspace, in the same
-- tiles every time (login-layout.lua does the placing, and picks up again if
-- Hyprland reloads partway). Only the login launch is placed: apps you open
-- later open wherever you are. Super+Shift+R puts them all back: it reopens the
-- ones that have closed, moves back the ones that are out of place, and shows
-- these workspaces.
--
-- Each group is one workspace:
--   monitor    part of the monitor's description (hyprctl monitors | grep description)
--   workspace  1-10, counted per monitor the way Super+1..0 counts them
--   column     for a single column of tiles, its apps from top to bottom, so
--              reopening can put them back in order
-- Each app, started in the order listed:
--   id         a name, for split
--   class      its window class (hyprctl clients | grep class)
--   run        the command that starts it
--   split      the app whose tile this one splits; a tall tile splits top and
--              bottom, a wide one left and right, and the new app goes below
--              or to the right. Without it, the new app splits the last one.
--   group      true to make it a tab group (Super+G) once it opens; the next
--              app that splits it opens as a tab in the group instead
--   console    true to move it to the Quake console (Super+`) once it opens

local layout = {
  {
    -- Left, portrait: Slack, TimeKeeper, Linear, Discord in four equal rows.
    -- Each split halves a tile, so the bottom half is split off first.
    monitor = "S34J55x",
    workspace = 1,
    column = { "slack", "timekeeper", "linear", "discord" },
    apps = {
      { id = "slack", class = "slack", run = o.launch("slack") },
      { id = "linear", class = "chrome-linear.app__-Default", run = o.launch_webapp("https://linear.app"), split = "slack" },
      { id = "timekeeper", class = "timekeeper", run = o.launch("timekeeper"), split = "slack" },
      { id = "discord", class = "chrome-discord.com__channels_@me-Default", run = o.launch_webapp("https://discord.com/channels/@me"), split = "linear" },
    },
  },
  {
    -- Right: Chrome and Claude as tabs, Claude showing. The console opens
    -- first so it doesn't join the group.
    monitor = "C34J79x",
    workspace = 3,
    apps = {
      { id = "console", class = "foot", run = o.launch("foot"), console = true },
      { id = "chrome", class = "google-chrome", run = o.launch("google-chrome-stable"), group = true },
      { id = "claude", class = "com.anthropic.Claude", run = o.launch("claude-desktop"), split = "chrome" },
    },
  },
}

local login_layout = require("hypr.login-layout")

hl.on("hyprland.start", function()
  login_layout.start(layout)
end)

-- Every config load, so a reload during login carries on where it stopped.
login_layout.resume(layout)

-- Super+Shift+R (bindings.lua).
o.linux_setup.reopen_login_apps = function()
  login_layout.reopen(layout)
end

-- Logs what a resume would launch now, without launching anything:
--   hyprctl dispatch 'function() o.linux_setup.login_layout_pending() end'
o.linux_setup.login_layout_pending = function()
  login_layout.pending(layout)
end
