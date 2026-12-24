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
-- Reopening (M.reopen) runs the same list later in the session: apps that have
-- closed are launched, and open ones that are floating or on another workspace
-- are moved back. Their tiles are gone, so each splits the tallest tile left in
-- its column. At the end the column is put back in order, the tabs regrouped, and
-- each listed workspace shown on its monitor.
--
-- Hyprland can leave a window's tile in another workspace's layout, on another
-- monitor than the workspace the window reports. A reopen counts that as out of
-- place too.
--
-- Every step is logged: journalctl --user -b -t linux-setup-login-layout

local TAG = "linux-setup-login-layout"
local RULE = TAG
local WAIT_MS = 30000 -- give up on an app that hasn't opened a window by then
local MAX_AGE_S = 300 -- a login whose list hasn't finished by then is abandoned
local SETTLE_MS = 200 -- for a moved or opened window to take its tile
local CONSOLE = "special:qconsole"

local runtime, instance = os.getenv("XDG_RUNTIME_DIR"), os.getenv("HYPRLAND_INSTANCE_SIGNATURE")
local MARKER = runtime and instance and (runtime .. "/hypr/" .. instance .. "/" .. TAG)

local steps, step, opened, timer, resume_timer = {}, nil, {}, nil, nil
local busy = false -- a login or reopen is still working through its list
local on_done = nil -- runs once when the list is finished
local moved = {} -- ids of the open apps a reopen has moved back

local function quote(text)
  return "'" .. (tostring(text):gsub("'", [['\'']])) .. "'"
end

local function log(message)
  os.execute("logger -t " .. TAG .. " " .. quote(message))
end

local function notify(message)
  hl.exec_cmd("notify-send 'Login apps' " .. quote(message))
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
    elseif key == "mode" then
      state.mode = a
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

local function connected_monitor(model)
  for _, monitor in ipairs(hl.get_monitors()) do
    if monitor.description:find(model, 1, true) then
      return monitor
    end
  end
end

local function find_monitor(model)
  return connected_monitor(model) or hl.get_active_monitor()
end

-- Whether the middle of a window's tile is within a monitor.
local function tile_on(window, monitor)
  local width, height = monitor.width / monitor.scale, monitor.height / monitor.scale
  if monitor.transform % 2 == 1 then
    width, height = height, width
  end
  local x = window.at.x + window.size.x / 2 - monitor.x
  local y = window.at.y + window.size.y / 2 - monitor.y
  return x >= 0 and x < width and y >= 0 and y < height
end

-- The mapped, tiled windows of an app list that are on their own workspace,
-- with their tiles on its monitor.
local function windows_in_place(group)
  local monitor = find_monitor(group.monitor)
  local id = o.workspaces.workspace_id(monitor, group.workspace)
  local wanted, found = {}, {}
  for _, app in ipairs(group.apps) do
    wanted[app.class] = app.id
  end
  for _, window in ipairs(hl.get_windows()) do
    local app = window.mapped and not window.floating and wanted[window.class]
    if app and not found[app] and window.workspace and window.workspace.id == id and tile_on(window, monitor) then
      found[app] = window
    end
  end
  return found
end

-- What a missing app should open against: the tallest tile in its column, or
-- the group's tabs if any are open. nil leaves it to the workspace's focus.
local function reopen_target(group)
  local best
  for _, window in pairs(windows_in_place(group)) do
    if group.column then
      if not best or window.size.y > best.size.y then
        best = window
      end
    elseif window.group then
      best = window
    end
  end
  return best and best.address
end

local function exit_fullscreen(window)
  if (window.fullscreen or 0) == 0 then
    return false
  end
  local mode = window.fullscreen == 1 and "maximized" or "fullscreen"
  hl.dispatch(hl.dsp.window.fullscreen({ mode = mode, action = "unset", window = "address:" .. window.address }))
  return true
end

-- Swaps a column's windows into its listed order; the tiles keep their sizes.
-- Returns whether anything moved.
local function sort_column(group)
  local found, current, want = windows_in_place(group), {}, {}
  local changed = false
  for _, id in ipairs(group.column) do
    if found[id] then
      want[#want + 1] = found[id].address
      current[#current + 1] = { address = found[id].address, y = found[id].at.y }
    end
  end
  table.sort(current, function(a, b)
    return a.y < b.y
  end)
  for i, address in ipairs(want) do
    for j = i + 1, #current do
      if current[i].address ~= address and current[j].address == address then
        hl.dispatch(hl.dsp.window.swap({
          window = "address:" .. current[i].address,
          target = "address:" .. address,
        }))
        current[i], current[j] = current[j], current[i]
        changed = true
      end
    end
  end
  return changed
end

-- Puts a group's in-place windows in one tab group, if its list has one.
-- Returns whether anything changed.
local function regroup(group)
  local found, head, tabbed = windows_in_place(group), nil, false
  for _, app in ipairs(group.apps) do
    local window = not app.console and found[app.id]
    tabbed = tabbed or app.group
    if window and (not head or (window.group and not head.group)) then
      head = window
    end
  end
  if not (tabbed and head) then
    return false
  end

  local changed = false
  if not head.group then
    exit_fullscreen(head)
    hl.dispatch(hl.dsp.group.toggle({ window = "address:" .. head.address }))
    changed = true
  end
  local members = {}
  for _, window in ipairs(hl.get_windows()) do
    if window.address == head.address then
      head = window
    end
  end
  for _, window in ipairs(head.group and head.group.members or {}) do
    members[window.address] = true
  end
  for _, app in ipairs(group.apps) do
    local window = not app.console and found[app.id]
    if window and head.group and not members[window.address] then
      exit_fullscreen(window)
      if window.group then
        hl.dispatch(hl.dsp.window.move({ out_of_group = true, window = "address:" .. window.address }))
      end
      head.group:add(window)
      changed = true
    end
  end
  return changed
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

-- A workspace showing on another monitor.
local function visible_elsewhere(monitor)
  for _, other in ipairs(hl.get_monitors()) do
    if other.name ~= monitor.name and other.active_workspace then
      return other.active_workspace.id
    end
  end
end

-- Tiles an open app on its own workspace again. regroup adds it to its tabs.
local function move_back(current)
  local window = "address:" .. current.move
  local monitor = find_monitor(current.monitor)
  local id = o.workspaces.workspace_id(monitor, current.workspace)
  local target = reopen_target(current.reopen)
  local detour
  o.workspaces.focus(current.workspace, monitor.name)()
  if target then
    hl.dispatch(hl.dsp.focus({ window = "address:" .. target }))
  end

  for _, open in ipairs(hl.get_windows()) do
    if open.address == current.move then
      exit_fullscreen(open)
      if open.group then
        hl.dispatch(hl.dsp.window.move({ out_of_group = true, window = window }))
      end
      if open.floating then
        hl.dispatch(hl.dsp.window.float({ action = "off", window = window }))
      end
      -- Already on its workspace but tiled elsewhere: moving it there does
      -- nothing until it has been on another one.
      if open.workspace and open.workspace.id == id then
        detour = visible_elsewhere(monitor)
      end
    end
  end
  if detour then
    hl.dispatch(hl.dsp.window.move({ workspace = tostring(detour), follow = false, window = window }))
  end
  hl.dispatch(hl.dsp.window.move({
    workspace = tostring(id),
    follow = false,
    window = window,
  }))
  moved[#moved + 1] = current.id
  log("moved " .. current.id .. " back")
  -- Let it take its tile before the next app measures the column.
  timer = hl.timer(next_step, { timeout = SETTLE_MS, type = "oneshot" })
end

launch_next = function()
  step = table.remove(steps, 1)
  if not step then
    clear_marker()
    busy = false
    log("done")
    local finish = on_done
    on_done = nil
    if finish then
      finish()
    end
    return
  end

  if step.move then
    move_back(step)
    return
  end

  local monitor = find_monitor(step.monitor)
  o.workspaces.focus(step.workspace, monitor.name)()
  local target = step.split and opened[step.split]
  if step.reopen then
    target = reopen_target(step.reopen)
  end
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
    if done.group and not window.group then
      -- An app that splits it later joins as a tab (group:auto_group).
      hl.dispatch(hl.dsp.group.toggle({ window = "address:" .. window.address }))
    end
    if done.console then
      if window.group then
        hl.dispatch(hl.dsp.window.move({ out_of_group = true, window = "address:" .. window.address }))
      end
      -- Moving a window onto the Quake console, as Super+Shift+` does, keeps
      -- Omarchy from also seeding the new console with its agent picker.
      hl.dispatch(hl.dsp.window.move({ workspace = CONSOLE, follow = false, window = "address:" .. window.address }))
    end
    next_step()
  end, { timeout = 1, type = "oneshot" })
end

hl.on("window.open", on_window)
hl.on("window.class", on_window)

-- An open app's window to move back: none if one is in place already or its
-- monitor is off, and a tiled window before a floating one. Any terminal has
-- the console's class, so the console is left alone.
local function stray(group, app, in_place)
  if app.console or in_place[app.id] or not connected_monitor(group.monitor) then
    return nil
  end
  local best
  for _, window in ipairs(hl.get_windows()) do
    if window.mapped and window.class == app.class and (not best or (best.floating and not window.floating)) then
      best = window
    end
  end
  return best and best.address
end

-- Whether a window reports its group's workspace but has its tile elsewhere.
local function tiled_elsewhere(group, address)
  local monitor = find_monitor(group.monitor)
  local id = o.workspaces.workspace_id(monitor, group.workspace)
  for _, window in ipairs(hl.get_windows()) do
    if window.address == address then
      return not window.floating and window.workspace and window.workspace.id == id and not tile_on(window, monitor)
    end
  end
end

-- The apps still to open, in order, and for a reopen the ones to move back. With a marker (a resume after a reload),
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

  local todo, found, stuck = {}, {}, 0
  for _, group in ipairs(layout) do
    local reopen = state and state.mode == "reopen" and group or nil
    local in_place = reopen and windows_in_place(group)
    for _, app in ipairs(group.apps) do
      local move = reopen and stray(group, app, in_place)
      if existing[app.class] and not move then
        found[app.id] = existing[app.class]
      else
        -- Windows tiled on the wrong monitor go first: until they leave, they
        -- take up room in the column the others are measured against.
        local at = #todo + 1
        if move and tiled_elsewhere(group, move) then
          stuck = stuck + 1
          at = stuck
        end
        table.insert(todo, at, {
          id = app.id,
          class = app.class,
          run = app.run,
          split = app.split,
          group = app.group,
          console = app.console,
          monitor = group.monitor,
          workspace = group.workspace,
          reopen = reopen,
          move = move or nil,
        })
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
-- apps = { { id, class, run, split?, group?, console? }, ... }, column? = { id,
-- ... } from top to bottom }, opened in order.
local function open_layout(layout, state)
  busy = true
  steps, opened = plan(layout, state)
  launch_next()
end

-- Before a reopen: a fullscreen window reports the screen's size and position,
-- not its tile's, which would throw off the column. Returns whether any was.
local function exit_column_fullscreen(layout)
  local changed = false
  for _, group in ipairs(layout) do
    if group.column then
      for _, window in pairs(windows_in_place(group)) do
        changed = exit_fullscreen(window) or changed
      end
    end
  end
  return changed
end

-- Shows each group's workspace on its monitor, then focuses the monitor that had
-- focus, and the window that did if it is on one of those workspaces.
local function show_layout(layout, monitor_name, address)
  local shown = {}
  for _, group in ipairs(layout) do
    local monitor = connected_monitor(group.monitor)
    if monitor then
      o.workspaces.focus(group.workspace, monitor.name)()
      shown[o.workspaces.workspace_id(monitor, group.workspace)] = true
    end
  end
  if monitor_name and hl.get_monitor(monitor_name) then
    hl.dispatch(hl.dsp.focus({ monitor = monitor_name }))
  end
  for _, window in ipairs(hl.get_windows()) do
    if window.address == address and window.workspace and shown[window.workspace.id] then
      hl.dispatch(hl.dsp.focus({ window = "address:" .. address }))
    end
  end
end

-- Once a reopen's list is done: order the columns, regroup the tabs, then show
-- the listed workspaces. The delay lets the last window take its
-- tile first.
local function finish_reopen(layout, focused, opening)
  local address = focused and focused.address
  local monitor = hl.get_active_monitor()
  local monitor_name = monitor and monitor.name
  local tidied = exit_column_fullscreen(layout)
  on_done = function()
    hl.timer(function()
      for _, group in ipairs(layout) do
        if group.column then
          tidied = sort_column(group) or tidied
        end
        tidied = regroup(group) or tidied
      end
      show_layout(layout, monitor_name, address)
      if #moved > 0 then
        notify("Moved back: " .. table.concat(moved, ", "))
      elseif tidied then
        notify("Tiles and tabs are back in place.")
      elseif not opening then
        notify("They are all open and in place.")
      end
    end, { timeout = SETTLE_MS, type = "oneshot" })
  end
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
  busy = true
  log("reload " .. age .. "s after " .. (state.mode or "login") .. ": resuming")
  -- Let the reload finish applying before focusing or launching anything.
  resume_timer = hl.timer(function()
    if state.mode == "reopen" then
      finish_reopen(layout, nil, true)
    end
    open_layout(layout, state)
  end, { timeout = 1000, type = "oneshot" })
end

-- Later in the session: opens the listed apps that have no window, and moves
-- back the open ones that are out of place.
function M.reopen(layout)
  if busy then
    log("reopen: already opening apps")
    return
  end
  local state = { mode = "reopen", launched = {} }
  local opening, moving = 0, 0
  for _, app in ipairs((plan(layout, state))) do
    if app.move then
      moving = moving + 1
    else
      opening = opening + 1
    end
  end
  log("reopen: opening " .. opening .. " apps, moving " .. moving)
  moved = {}
  write_marker("start " .. os.time(), "w")
  write_marker("mode reopen now")
  finish_reopen(layout, hl.get_active_window(), opening > 0)
  open_layout(layout, state)
end

-- Logs the apps a resume would launch now, without launching anything.
function M.pending(layout)
  local ids = {}
  for _, app in ipairs((plan(layout, read_marker() or { launched = {} }))) do
    ids[#ids + 1] = app.id .. (app.move and " (move)" or "") .. (app.wait and " (wait " .. app.wait .. "ms)" or "")
  end
  log("pending: " .. (#ids > 0 and table.concat(ids, ", ") or "none"))
end

-- Reachable from hyprctl for trying a layout without logging out:
--   hyprctl dispatch 'function() o.linux_setup.open_layout({ ... }) end'
o.linux_setup = o.linux_setup or {}
o.linux_setup.open_layout = open_layout
o.linux_setup.login_layout = M

return M
