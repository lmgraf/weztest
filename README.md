# Weztest

Weztest is a Lua testing library for WezTerm plugins. It provides an isolated
fake `wezterm` module, controls for test scenarios, and observations that tests
can assert against.

The environment lifecycle and shared WezTerm module behavior are available.
Mux objects and external effects follow in separate milestones.

See [docs/shared-module.md](docs/shared-module.md) for the shared module API
and a runnable walkthrough.

## Development

The project uses Lua 5.4, Busted, and StyLua. Install those tools locally, then
run the test suite and formatting check from the repository root:

```sh
busted
lua examples/core.lua
lua examples/shared_module.lua
stylua --check .
```

`busted` discovers specs under `tests/` and loads project modules from `lua/`.
`lua examples/core.lua` and `lua examples/shared_module.lua` run the standalone
lifecycle and shared-module examples. StyLua checks Lua files without changing
them; run `stylua .` to apply formatting.
