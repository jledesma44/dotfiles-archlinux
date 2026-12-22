-- Extra autostart processes.
-- o.launch_on_start("my-service")
o.exec_on_start("busctl --user set-property org.a11y.Bus /org/a11y/bus org.a11y.Status IsEnabled b true")
