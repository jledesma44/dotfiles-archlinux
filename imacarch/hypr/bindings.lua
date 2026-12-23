-- Keep only your personal keybinding overrides here. Add new bindings with
-- o.bind or replace defaults with o.rebind.

-- See current bindings and descriptions:
--   omarchy menu keybindings --print

-- To disable every Omarchy default binding, set this in
-- ~/.config/hypr/hyprland.lua before require("default.hypr.omarchy"), then add
-- only the bindings you want below:
--   omarchy_default_bindings = false

-- To disable all preinstalled app/webapp bindings, set:
--   omarchy_preinstalled_bindings = false

-- Add a new binding.
-- o.bind("SUPER + SHIFT + R", "SSH", "alacritty -e ssh your-server")

-- Change an existing binding. o.rebind takes the same arguments as o.bind.
-- This example replaces the default file manager with Flea.
-- o.rebind("SUPER + SHIFT + F", "File manager", { launch = "flea" })

-- Disable a default binding without replacing it.
-- hl.unbind("SUPER + SHIFT + B")

-- Logitech MX Keys examples:
-- o.bind("SUPER + H", nil, "voxtype record toggle")
-- o.bind("SUPER + PERIOD", nil, { panel = "omarchy.emojis" })

-- Mighty Mouse: label the clickable items of the focused window, type a label to click it.
-- In Firefox, hand the key to Surfingkeys' link hints instead. Settings come from
-- hypr/mighty-mouse.lua, which the Mighty Mouse settings panel writes.
local function mighty_mouse()
  local window = hl.get_active_window()
  local class = ((window and window.class) or ""):lower()
  if class:find("^firefox") then
    hl.dispatch(hl.dsp.send_key_state({ mods = "", key = "F", state = "down" }))
    hl.timer(function()
      hl.dispatch(hl.dsp.send_key_state({ mods = "", key = "F", state = "up" }))
    end, { timeout = 50, type = "oneshot" })
  else
    hl.exec_cmd("omarchy-shell shell toggle jledesma44.mighty-mouse")
  end
end

local ok, mm = pcall(dofile, os.getenv("HOME") .. "/.config/hypr/mighty-mouse.lua")
if not ok or type(mm) ~= "table" then mm = {} end
local mm_key = "SUPER + SEMICOLON"
if type(mm.keybind) == "string" and mm.keybind:match("^[%u%d][%u%d +]*[%u%d]$") then mm_key = mm.keybind end

if mm.launch_at_login ~= false and mm.suspended ~= true then
  o.bind(mm_key, "Mighty Mouse", mighty_mouse)
  if not mm_key:find("SHIFT") then
    local shifted = mm_key:gsub(" %+ ([%u%d]+)$", " + SHIFT + %1")
    o.bind(shifted, "Mighty Mouse on the app itself", { panel = "jledesma44.mighty-mouse" })
  end
end
