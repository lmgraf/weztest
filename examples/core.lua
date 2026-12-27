package.path = "./lua/?.lua;./lua/?/init.lua;" .. package.path

local weztest = require("weztest")
local previous_wezterm = package.loaded.wezterm
local env = weztest.new()

env.wezterm.example_state = "kept across reinstall"
env:install({ modules = { "example_plugin" } })
assert(require("wezterm") == env.wezterm)

env:uninstall()
assert(package.loaded.wezterm == previous_wezterm)

env:install({ modules = { "example_plugin" } })
assert(require("wezterm") == env.wezterm)
assert(env.wezterm.example_state == "kept across reinstall")

env:destroy()
assert(package.loaded.wezterm == previous_wezterm)
