local settings_path = os.getenv("HOME") .. "/.config/omarchy/mighty-mouse.json"

local function read_settings()
  local s = { launch_at_login = true, accessibility = true, suspended = false, keybind = "SUPER + SEMICOLON", scroll_keybind = "SUPER + APOSTROPHE", search_keybind = "SUPER + PERIOD" }
  local file = io.open(settings_path, "r")
  if not file then return s end
  local text = file:read("*a") or ""
  file:close()
  for _, name in ipairs({ "launch_at_login", "accessibility", "suspended" }) do
    local value = text:match('"' .. name .. '"%s*:%s*(%a+)')
    if value == "true" then s[name] = true elseif value == "false" then s[name] = false end
  end
  for _, name in ipairs({ "keybind", "scroll_keybind", "search_keybind" }) do
    local keybind = text:match('"' .. name .. '"%s*:%s*"([%u%d +]+)"')
    if keybind and keybind:match("^[%u%d][%u%d +]*[%u%d]$") then s[name] = keybind end
  end
  return s
end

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

local s = read_settings()

if s.accessibility then
  o.exec_on_start("busctl --user set-property org.a11y.Bus /org/a11y/bus org.a11y.Status IsEnabled b true")
end

if s.launch_at_login and not s.suspended then
  o.bind(s.keybind, "Mighty Mouse", mighty_mouse)
  if not s.keybind:find("SHIFT") then
    local shifted = s.keybind:gsub(" %+ ([%u%d]+)$", " + SHIFT + %1")
    o.bind(shifted, "Mighty Mouse on the app itself", { panel = "jledesma44.mighty-mouse" })
  end
  o.bind(s.scroll_keybind, "Mighty Mouse scroll", function()
    hl.exec_cmd("omarchy-shell shell summon jledesma44.mighty-mouse '{\"mode\":\"scroll\"}'")
  end)
  o.bind(s.search_keybind, "Mighty Mouse search", function()
    hl.exec_cmd("omarchy-shell shell summon jledesma44.mighty-mouse '{\"mode\":\"search\"}'")
  end)
end
