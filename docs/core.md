# Core environment

Weztest creates an isolated fake `wezterm` module for each test environment. The
core API manages that fake in `package.loaded` and restores the module cache
when the environment is detached or destroyed. It does not implement WezTerm
APIs; later Weztest subsystems add those behaviors to `env.wezterm`.

## Create an environment

```lua
local weztest = require("weztest")
local env = weztest.new()
```

Requiring `weztest` and calling `new()` do not install the fake or modify
`package.loaded`. Each environment owns a distinct, stable `env.wezterm` table.

## Install and uninstall

The `install()` method installs Weztest's fake wezterm module as a dependency in
`package.loaded`. Only modules that are required **after** the environment is
installed will receive the fake wezterm instance.

```lua
env:install({ modules = { "workspace_manager" } })
assert(require("wezterm") == env.wezterm)
```

`modules` is an optional list of modules to clear from `package.loaded` when
the module is uninstalled. It does not limit which modules can see the fake:
`install()` always puts `env.wezterm` in `package.loaded.wezterm`, so any
module that calls `require("wezterm")` while the environment is installed
receives the fake.

> Hint: Clearing `workspace_manager` also clears cached descendants such as
> `workspace_manager.settings`.

If the plugin was required before installation, any variable still holding that
old plugin remains unchanged; use the new `require` result after installation.
Unlisted module entries keep the fake wezterm module. Installation does not
change `package.preload`, `package.path`, `_G`, or Lua source files.

> Hint: Only one Weztest environment can be installed in a Lua process at a
> time. Installing an environment twice, or installing a second environment
> while one is active, raises an error without changing the current
> installation.

`uninstall()` removes modules loaded in the listed namespaces during that
installation and restores the values that were cached before installation,
including the previous `package.loaded.wezterm`. It preserves the fake table
and its state, so the same environment can be installed again. Calling
`uninstall()` when already uninstalled is harmless.

## Destroy an environment

Use `destroy()` as the terminal cleanup operation, including from Busted's
`after_each` hook. It uninstalls the environment if needed, runs its cleanup
hooks, and prevents later installation. Calling `destroy()` more than once is
harmless.

```lua
local weztest = require("weztest")
local env

before_each(function()
  env = weztest.new()
end)

after_each(function()
  env:destroy()
end)
```

Weztest subsystems can register internal hooks with `on_uninstall` or
`on_destroy` through the internal `weztest.environment` module. Hooks run in
reverse registration order. Uninstall hooks run on every uninstall; destroy
hooks run once during terminal destruction. An uninstall hook belongs to the
current installation and is cleared afterward; a subsystem registers a new
one after reinstalling. If a hook errors, Weztest continues
running the remaining hooks and restores the module cache before reporting the
errors. Hook registration is an internal subsystem mechanism, not part of the
plugin-facing environment API.

## Runnable example

Run `lua examples/core.lua` from the repository root. The example shows fake
module installation, cache restoration, and reinstalling the same environment
with its fake state intact.
