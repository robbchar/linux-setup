-- Opens a list of apps, each on its own monitor and workspace, in tiles that
-- come out the same every time. autostart.lua holds the list and calls this at
-- login.
--
-- A new tiled window splits the focused window on its workspace (dwindle's
-- use_active_for_splits), so the apps start one at a time: show the app's
-- workspace, focus the window it should split, launch it, and wait for its
-- window before starting the next. A rule keeps each window on its workspace
-- if you switch away while it starts, and goes off once the window opens, so
-- apps opened later open wherever you are.

local RULE = "linux-setup-login-layout"
local WAIT_MS = 30000 -- give up on an app that hasn't opened a window by then
local CONSOLE = "special:qconsole"

local steps, step, opened, timer = {}, nil, {}, nil

-- Window rules match by regex; classes like "chrome-open.spotify.com__-Default"
-- have dots in them.
local function literal(text)
  return (text:gsub("[%^%$%(%)%.%[%]%*%+%?%{%}|\\]", "\\%0"))
end

local function find_monitor(model)
  for _, monitor in ipairs(hl.get_monitors()) do
    if monitor.description:find(model, 1, true) then
      return monitor
    end
  end
  return hl.get_active_monitor()
end

local launch_next

local function next_step()
  hl.window_rule({ name = RULE, enabled = false })
  if timer then
    timer:set_enabled(false)
    timer = nil
  end
  step = nil
  launch_next()
end

launch_next = function()
  step = table.remove(steps, 1)
  if not step then
    return
  end

  local monitor = find_monitor(step.monitor)
  o.workspaces.focus(step.workspace, monitor.name)()
  local target = step.split and opened[step.split]
  if target then
    hl.dispatch(hl.dsp.focus({ window = "address:" .. target }))
  end

  hl.window_rule({
    name = RULE,
    enabled = true,
    match = { class = "^(" .. literal(step.class) .. ")$" },
    monitor = monitor.name,
    workspace = o.workspaces.workspace_id(monitor, step.workspace) .. " silent",
  })
  timer = hl.timer(next_step, { timeout = WAIT_MS, type = "oneshot" })
  hl.exec_cmd(step.run)
end

-- window.class can fire before the window is shown (foot sets its class first),
-- so only a mapped window counts. Checking both events still catches an app
-- that sets its class after it opens.
local function on_window(window)
  if not (step and window and window.mapped and window.class == step.class) then
    return
  end
  local done = step
  step = nil
  opened[done.id] = window.address

  -- Let the open finish before moving focus or the window again.
  hl.timer(function()
    if done.console then
      -- Moving a window onto the Quake console, as Super+Shift+` does, keeps
      -- Omarchy from also seeding the new console with its agent picker.
      hl.dispatch(hl.dsp.window.move({ workspace = CONSOLE, follow = false, window = "address:" .. window.address }))
    end
    next_step()
  end, { timeout = 1, type = "oneshot" })
end

hl.on("window.open", on_window)
hl.on("window.class", on_window)

-- layout: a list of { monitor = <part of its description>, workspace = <1-10>,
-- apps = { { id, class, run, split?, console? }, ... } }, opened in order.
local function open_layout(layout)
  steps, opened = {}, {}
  for _, group in ipairs(layout) do
    for _, app in ipairs(group.apps) do
      steps[#steps + 1] = {
        id = app.id,
        class = app.class,
        run = app.run,
        split = app.split,
        console = app.console,
        monitor = group.monitor,
        workspace = group.workspace,
      }
    end
  end
  launch_next()
end

-- Reachable from hyprctl for trying a layout without logging out:
--   hyprctl dispatch 'function() o.linux_setup.open_layout({ ... }) end'
o.linux_setup = o.linux_setup or {}
o.linux_setup.open_layout = open_layout

return open_layout
