-- Apps that open at login, each on its own monitor and workspace, in the same
-- tiles every time (login-layout.lua does the placing). Only the login launch
-- is placed: apps you open later open wherever you are.
--
-- Each group is one workspace:
--   monitor    part of the monitor's description (hyprctl monitors | grep description)
--   workspace  1-10, counted per monitor the way Super+1..0 counts them
-- Each app, started in the order listed:
--   id         a name, for split
--   class      its window class (hyprctl clients | grep class)
--   run        the command that starts it
--   split      the app whose tile this one splits; a tall tile splits top and
--              bottom, a wide one left and right, and the new app goes below
--              or to the right. Without it, the new app splits the last one.
--   console    true to move it to the Quake console (Super+`) once it opens

local layout = {
  {
    monitor = "S34J55x", -- left, portrait: four equal rows
    workspace = 1,
    apps = {
      { id = "spotify", class = "chrome-open.spotify.com__-Default", run = o.launch_webapp("https://open.spotify.com/") },
      { id = "timekeeper", class = "timekeeper", run = o.launch("timekeeper"), split = "spotify" },
      { id = "discord", class = "chrome-discord.com__channels_@me-Default", run = o.launch_webapp("https://discord.com/channels/@me"), split = "spotify" },
      { id = "slack", class = "slack", run = o.launch("slack"), split = "timekeeper" },
    },
  },
  {
    monitor = "C34J79x", -- right: side by side
    workspace = 3,
    apps = {
      { id = "claude", class = "com.anthropic.Claude", run = o.launch("claude-desktop") },
      { id = "chrome", class = "google-chrome", run = o.launch("google-chrome-stable"), split = "claude" },
      { id = "console", class = "foot", run = o.launch("foot"), console = true },
    },
  },
}

local open_layout = require("hypr.login-layout")

hl.on("hyprland.start", function()
  open_layout(layout)
end)
