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
--
-- A config reload starts a fresh Lua state, which drops the pending timer and
-- window watch, and Omarchy can reload during login (its monitor watcher does
-- when a monitor wakes without a mode). So login leaves a marker in this
-- Hyprland instance's runtime folder, and every config load that finds it
-- carries on with the apps that have no window yet. The marker goes once the
-- list is done; one older than MAX_AGE_S is dropped, so a reload later in the
-- day launches nothing.
--
-- Every step is logged: journalctl --user -b -t linux-setup-login-layout

local TAG = "linux-setup-login-layout"
local RULE = TAG
local WAIT_MS = 30000 -- give up on an app that hasn't opened a window by then
local MAX_AGE_S = 300 -- a login whose list hasn't finished by then is abandoned
local CONSOLE = "special:qconsole"

local runtime, instance = os.getenv("XDG_RUNTIME_DIR"), os.getenv("HYPRLAND_INSTANCE_SIGNATURE")
local MARKER = runtime and instance and (runtime .. "/hypr/" .. instance .. "/" .. TAG)

local steps, step, opened, timer, resume_timer = {}, nil, {}, nil, nil

local function quote(text)
  return "'" .. (tostring(text):gsub("'", [['\'']])) .. "'"
end

local function log(message)
  os.execute("logger -t " .. TAG .. " " .. quote(message))
end

-- The marker holds "start <time>" and a "launched <id> <time>" line per launch.
local function read_marker()
  local file = MARKER and io.open(MARKER, "r")
  if not file then
    return nil
  end
  local state = { launched = {} }
  for line in file:lines() do
    local key, a, b = line:match("^(%S+) (%S+) ?(%S*)$")
    if key == "start" then
      state.start = tonumber(a)
    elseif key == "launched" then
      state.launched[a] = tonumber(b)
    end
  end
  file:close()
  return state.start and state or nil
end

local function write_marker(line, mode)
  local file = MARKER and io.open(MARKER, mode or "a")
  if file then
    file:write(line, "\n")
    file:close()
  end
end

local function clear_marker()
  if MARKER then
    os.remove(MARKER)
  end
end

-- Window rules match by regex; classes like "chrome-discord.com__channels_@me-Default"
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
    clear_marker()
    log("done")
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

  local current = step
  timer = hl.timer(function()
    log("timeout: " .. current.id .. " opened no window in " .. WAIT_MS / 1000 .. "s")
    next_step()
  end, { timeout = current.wait or WAIT_MS, type = "oneshot" })

  if current.wait then
    -- Launched before a reload; launching again could open a second window.
    log("waiting for " .. current.id .. ", launched before the reload")
  else
    write_marker("launched " .. current.id .. " " .. os.time())
    log("launch " .. current.id .. ": " .. current.run)
    hl.exec_cmd(current.run)
  end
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
  log("opened " .. done.id)

  -- Let the open finish before moving focus or the window again.
  hl.timer(function()
    if done.group then
      -- An app that splits it later joins as a tab (group:auto_group).
      hl.dispatch(hl.dsp.group.toggle({ window = "address:" .. window.address }))
    end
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

-- The apps still to open, in order. With a marker (a resume after a reload),
-- apps that already have a window are skipped, and an app launched less than
-- WAIT_MS ago is waited for instead of launched again.
local function plan(layout, state)
  local existing = {}
  if state then
    for _, window in ipairs(hl.get_windows()) do
      if window.mapped and window.class and not existing[window.class] then
        existing[window.class] = window.address
      end
    end
  end

  local todo, found = {}, {}
  for _, group in ipairs(layout) do
    for _, app in ipairs(group.apps) do
      if existing[app.class] then
        found[app.id] = existing[app.class]
      else
        todo[#todo + 1] = {
          id = app.id,
          class = app.class,
          run = app.run,
          split = app.split,
          group = app.group,
          console = app.console,
          monitor = group.monitor,
          workspace = group.workspace,
        }
      end
    end
  end

  local first = todo[1]
  local launched = first and state and state.launched[first.id]
  if launched then
    local left = WAIT_MS - (os.time() - launched) * 1000
    if left > 0 then
      first.wait = left
    end
  end
  return todo, found
end

-- layout: a list of { monitor = <part of its description>, workspace = <1-10>,
-- apps = { { id, class, run, split?, group?, console? }, ... } }, opened in order.
local function open_layout(layout, state)
  steps, opened = plan(layout, state)
  launch_next()
end

local M = {}

-- At login (hyprland.start).
function M.start(layout)
  write_marker("start " .. os.time(), "w")
  log("login: opening " .. #plan(layout) .. " apps")
  open_layout(layout)
end

-- On every config load: carries on after a reload during login.
function M.resume(layout)
  local state = read_marker()
  if not state then
    return
  end
  local age = os.time() - state.start
  if age > MAX_AGE_S then
    log("reload: dropping a marker from " .. age .. "s ago")
    clear_marker()
    return
  end
  log("reload " .. age .. "s after login: resuming")
  -- Let the reload finish applying before focusing or launching anything.
  resume_timer = hl.timer(function()
    open_layout(layout, state)
  end, { timeout = 1000, type = "oneshot" })
end

-- Logs the apps a resume would launch now, without launching anything.
function M.pending(layout)
  local ids = {}
  for _, app in ipairs((plan(layout, read_marker() or { launched = {} }))) do
    ids[#ids + 1] = app.id .. (app.wait and " (wait " .. app.wait .. "ms)" or "")
  end
  log("pending: " .. (#ids > 0 and table.concat(ids, ", ") or "none"))
end

-- Reachable from hyprctl for trying a layout without logging out:
--   hyprctl dispatch 'function() o.linux_setup.open_layout({ ... }) end'
o.linux_setup = o.linux_setup or {}
o.linux_setup.open_layout = open_layout
o.linux_setup.login_layout = M

return M
