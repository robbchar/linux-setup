-- Personal keybinding overrides, loaded after Omarchy's defaults
-- (/usr/share/omarchy/default/hypr/bindings/). Every binding needs a
-- description: it's what Super+K shows. See what a key does now with
--   omarchy menu keybindings --print
-- o.bind adds a binding; o.rebind replaces one (say what it replaced).
-- Hyprland reloads on save; check for mistakes with: hyprctl configerrors

o.linux_setup = o.linux_setup or {}

-- Super+Tab / Super+Shift+Tab: in a tab group (Super+G) of two or more windows,
-- show the next / previous tab. Anywhere else, go to the next / previous
-- workspace, which is all Omarchy binds them to.
function o.linux_setup.tab_or_workspace(step)
  local fn = function()
    local window = hl.get_active_window()
    if window and window.group and window.group.size > 1 then
      hl.dispatch(step > 0 and hl.dsp.group.next() or hl.dsp.group.prev())
    else
      hl.dispatch(hl.dsp.focus({ workspace = step > 0 and "m+1" or "m-1" }))
    end
  end
  -- Lets the Super+K menu run it too (it replays binds through hyprctl dispatch).
  o.bind_expressions[fn] = "o.linux_setup.tab_or_workspace(" .. step .. ")"
  return fn
end

-- Replaces Omarchy's "Next workspace" / "Previous workspace" (kept outside groups).
o.rebind("SUPER + TAB", "Next tab in a group, or next workspace", o.linux_setup.tab_or_workspace(1))
o.rebind("SUPER + SHIFT + TAB", "Previous tab in a group, or previous workspace", o.linux_setup.tab_or_workspace(-1))

-- Opens the login apps (autostart.lua) that have closed, and moves back the
-- ones that are out of place.
local function reopen_login_apps()
  o.linux_setup.reopen_login_apps()
end
o.bind_expressions[reopen_login_apps] = "o.linux_setup.reopen_login_apps"
o.bind("SUPER + SHIFT + R", "Put login apps back in place", reopen_login_apps)

-- Drops Omarchy's Super+Shift+M ("Music", which opens Spotify); Spotify isn't used.
hl.unbind("SUPER + SHIFT + M")
