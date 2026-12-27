# Weztest

Weztest is a Lua testing library for WezTerm plugins. It will provide an
isolated fake `wezterm` module, controls for test scenarios, and observations
that tests can assert against.

The core environment lifecycle and public entry point are being developed
first. Shared WezTerm behavior, mux objects, and external effects follow in
separate milestones.

## Development

The project uses Lua 5.4, Busted, and StyLua. Install those tools locally, then
run the test suite and formatting check from the repository root:

```sh
busted
lua examples/core.lua
stylua --check .
```

`busted` discovers specs under `tests/` and loads project modules from `lua/`.
`lua examples/core.lua` runs the standalone lifecycle example. StyLua checks Lua
files without changing them; run `stylua .` to apply formatting.
