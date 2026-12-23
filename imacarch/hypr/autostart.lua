-- Extra autostart processes.
-- o.launch_on_start("my-service")
local ok, mm = pcall(dofile, os.getenv("HOME") .. "/.config/hypr/mighty-mouse.lua")
if not ok or type(mm) ~= "table" or mm.accessibility ~= false then
  o.exec_on_start("busctl --user set-property org.a11y.Bus /org/a11y/bus org.a11y.Status IsEnabled b true")
end
