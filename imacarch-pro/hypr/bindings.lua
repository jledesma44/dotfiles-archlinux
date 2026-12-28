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

-- Mighty Mouse keybinds
do
	local p = os.getenv("HOME") .. "/.config/omarchy/plugins/jledesma44.mighty-mouse/hyprland.lua"
	local f = io.open(p)
	if f then
		f:close()
		dofile(p)
	end
end

-- Define browser window classes you want to intercept
local browsers = {
	["chromium"] = true,
	["google-chrome"] = true,
	["firefox-developer-edition"] = true,
	["firefox"] = true,
	["zen"] = true,
	["vivaldi-stable"] = true,
}

-- Unbind Omarchy's default Super + W
hl.unbind("SUPER + W")

-- Rebind Super + W to check the focused window's class
o.bind("SUPER + W", "Close tab or window", function()
	local win = hl.get_active_window()

	if win and browsers[win.class] then
		-- Send Ctrl + W to the browser to close the active tab
		hl.dispatch(hl.dsp.send_shortcut({ mods = "CTRL", key = "w" }))
	else
		-- Close the entire window for any non-browser app
		hl.dispatch(hl.dsp.window.close())
	end
end)

-- Disable the monitor scaling shortcuts
hl.unbind("SUPER + SLASH")
hl.unbind("SUPER + ALT + SLASH")
