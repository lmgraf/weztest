# Shared WezTerm module behavior

Each `weztest.new()` environment owns a stable fake `wezterm` table. Install it
before loading plugin modules, then destroy the environment when the scenario
ends:

```lua
local weztest = require("weztest")
local env = weztest.new()
env:install({ modules = { "my_plugin" } })
local plugin = require("my_plugin")
-- Exercise the plugin with env.wezterm.
env:destroy()
```

`uninstall()` restores `package.loaded` and clears installation-scoped event
registrations. The fake module and environment-scoped state remain available
for reinstall. `destroy()` runs cleanup hooks and prevents later installation.

## Global state

`wezterm.GLOBAL` is an empty, indexable table proxy backed by state private to
one environment. Assignments copy JSON-like values, so later changes to the
assigned Lua table do not change the stored value. Nested objects and arrays
are also accessed through indexable proxies.

Object keys must be strings. Array keys must be positive contiguous integers;
objects and arrays cannot mix keys. Values may be strings, finite numbers,
booleans, or nested JSON-like tables. Functions, metatables, cycles, holes, and
other key types are rejected.

```lua
wezterm.GLOBAL.saved = { workspace = { name = "docs" } }
wezterm.GLOBAL.saved.workspace.name = "notes"
assert(wezterm.GLOBAL.saved.workspace.name == "notes")
```

The fake uses Lua tables for these proxies, so `type(wezterm.GLOBAL)` returns
`"table"`. `destroy()` clears the backing store and detaches root and nested
proxies.

## Actions and events

Parameterized action constructors return WezTerm-shaped tables. Known unit
actions are direct values. Unlisted constructor names return generic action
tables so plugin configuration can continue.

```lua
local switch = wezterm.action.SwitchToWorkspace({ name = "docs" })
assert(switch.SwitchToWorkspace.name == "docs")
local pop = wezterm.action.PopKeyTable
assert(pop.PopKeyTable == true)
```

`wezterm.on(name, callback)` appends handlers in registration order and must be
called while the environment is installed. `wezterm.emit(name, ...)` forwards
all arguments, including trailing `nil` values. It stops when a callback
returns `false` and returns `false`; otherwise it returns `true`. Uninstalling
clears handlers. Register them again after reinstalling and reloading plugin
modules.

`wezterm.action_callback(callback)` registers the callback and returns an
`{ EmitEvent = event_name }` action. Tests can emit that event directly before
fake windows exist. Fake windows do not perform actions until the mux subplan.

## Formatting and helpers

- `wezterm.format(items)` concatenates ordered `{ Text = "..." }` values.
  Styling items do not add escape sequences; text is returned as supplied.
- `wezterm.column_width(text)` uses deterministic fake widths for workspace
  labels. ASCII and the default `●`, `○`, and `·` symbols occupy one column;
  `界` occupies two. `env.controls.set_column_width(text, width)` overrides an
  exact string for a test.
- `wezterm.config_builder()` returns a writable table without validating
  WezTerm options.
- `wezterm.add_to_config_reload_watch_list(path)` records the path in
  `env.observed.reload_watch_paths`; it does not watch the filesystem.
- `wezterm.log_info`, `log_warn`, and `log_error` append `{ level, args }`
  entries to `env.observed.logs`. Packed arguments preserve order and trailing
  `nil` values.

`env.observed` and `env.controls` are shared per-environment tables. Helper
modules add their fields to those tables rather than replacing the tables.

## Runnable example

Run `lua examples/shared_module.lua` from the repository root. It exercises
global state, actions, events, formatting, logs, config helpers, column widths,
and reload-watch records.

The fake does not validate every WezTerm config option, render styling, execute
actions, create mux objects, or watch files. Those behaviors belong to later
subplans.
