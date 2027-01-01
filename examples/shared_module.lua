package.path = "./lua/?.lua;./lua/?/init.lua;" .. package.path

local weztest = require("weztest")
local previous_wezterm = package.loaded.wezterm
local env = weztest.new()
env:install()
local wezterm = require("wezterm")

local assigned = { workspace = { name = "docs" } }
wezterm.GLOBAL.saved = assigned
assigned.workspace.name = "changed outside"
assert(wezterm.GLOBAL.saved.workspace.name == "docs")
wezterm.GLOBAL.saved.workspace.name = "notes"
assert(wezterm.GLOBAL.saved.workspace.name == "notes")

local switch = wezterm.action.SwitchToWorkspace({ name = "docs" })
assert(switch.SwitchToWorkspace.name == "docs")
assert(wezterm.action.PopKeyTable.PopKeyTable == true)

local event_calls = 0
wezterm.on("shared_module_example", function(...)
  local args = table.pack(...)
  assert(args.n == 2)
  assert(args[1] == "ready")
  assert(args[2] == nil)
  event_calls = event_calls + 1
  return false
end)
wezterm.on("shared_module_example", function()
  error("a false handler result must stop event dispatch")
end)
assert(wezterm.emit("shared_module_example", "ready", nil) == false)
assert(event_calls == 1)

local callback_args
local callback_action = wezterm.action_callback(function(...)
  callback_args = table.pack(...)
end)
assert(wezterm.emit(callback_action.EmitEvent, "window", nil, "pane") == true)
assert(callback_args.n == 3)
assert(callback_args[1] == "window" and callback_args[2] == nil)
assert(callback_args[3] == "pane")

assert(wezterm.format({
  { Text = "workspace: " },
  { Foreground = "blue" },
  { Text = "docs" },
}) == "workspace: docs")
assert(wezterm.column_width("docs") == 4)
env.controls.set_column_width("custom", 7)
assert(wezterm.column_width("custom") == 7)

local config = wezterm.config_builder()
config.color_scheme = "Example"
assert(config.color_scheme == "Example")

wezterm.log_info("loaded", nil, "example")
assert(env.observed.logs[1].level == "info")
assert(env.observed.logs[1].args.n == 3)
assert(env.observed.logs[1].args[2] == nil)

wezterm.add_to_config_reload_watch_list("./config/extra.lua")
assert(env.observed.reload_watch_paths[1] == "./config/extra.lua")

env:uninstall()
assert(wezterm.emit("shared_module_example", "after uninstall") == true)
env:destroy()
assert(package.loaded.wezterm == previous_wezterm)
