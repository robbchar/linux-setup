-- Personal input overrides, loaded after Omarchy's defaults
-- (/usr/share/omarchy/default/hypr/input.lua). Only settings that differ from
-- those go here. Omarchy's commented template of options was moved to
-- ~/.dotfiles-backup/ when the linux-setup repo linked this file.
-- Hyprland reloads on save; check for mistakes with: hyprctl configerrors

hl.config({
  input = {
    -- Slower pointer. Runs from -1 (slowest) to 1 (fastest); 0 is libinput's
    -- default, which felt far too fast.
    sensitivity = -0.7,
  },
})
