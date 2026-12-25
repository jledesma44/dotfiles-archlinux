-- virt-manager windows: click to focus, and the focused one is always on top.
local CLASS = "virt-manager"
local GAP, BORDER, TITLEBAR = 10, 2, 30

o.window("^virt-manager$", { no_follow_mouse = true })

local function is_virt(window)
  return window ~= nil and window.class == CLASS
end

hl.on("window.active", function(window)
  if is_virt(window) and window.floating then
    hl.dispatch(hl.dsp.window.bring_to_top())
  end
end)

local function set_geometry(window, g)
  hl.dispatch(hl.dsp.window.resize({ x = g.w, y = g.h, relative = false, window = window }))
  hl.dispatch(hl.dsp.window.move({ x = g.x, y = g.y, relative = false, window = window }))
end

local function work_area(monitor)
  local w, h = monitor.width / monitor.scale, monitor.height / monitor.scale
  if (monitor.transform or 0) % 2 == 1 then w, h = h, w end
  local r = monitor.reserved or {}
  local left, top = r.left or 0, r.top or 0
  return {
    x = monitor.x + left, y = monitor.y + top,
    w = math.floor(w - left - (r.right or 0)), h = math.floor(h - top - (r.bottom or 0)),
  }
end

-- Tiled windows are always drawn below floating ones, so expanding keeps the
-- window floating and fills the screen instead of tiling it.
local saved = {}
local function toggle_expand(window)
  local area = work_area(window.monitor)
  local inset = GAP + BORDER
  local full = {
    x = area.x + inset, y = area.y + inset + TITLEBAR,
    w = area.w - inset * 2, h = area.h - inset * 2 - TITLEBAR,
  }
  local at, size = window.at, window.size

  if window.floating and math.abs(size.x - full.w) <= 4 and math.abs(size.y - full.h) <= 4 then
    local w, h = math.min(1100, math.floor(area.w * 0.64)), math.min(760, math.floor(area.h * 0.68))
    set_geometry(window, saved[window.address] or {
      x = area.x + math.floor((area.w - w) / 2), y = area.y + math.floor((area.h - h) / 2), w = w, h = h,
    })
    saved[window.address] = nil
    return
  end

  if window.floating then
    saved[window.address] = { x = at.x, y = at.y, w = size.x, h = size.y }
  else
    hl.dispatch(hl.dsp.window.float({ action = "on", window = window }))
  end
  set_geometry(window, full)
end
o.virt_toggle_expand = toggle_expand

-- Same key as Omarchy's default, which every other app keeps.
o.rebind("SUPER + T", "Toggle window floating/tiling", function()
  local window = hl.get_active_window()
  if is_virt(window) and window.monitor and (window.fullscreen or 0) == 0 then
    toggle_expand(window)
  else
    hl.dispatch(hl.dsp.window.float({ action = "toggle" }))
  end
end)
