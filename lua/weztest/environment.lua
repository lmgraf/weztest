---@class WeztestInstallOptions
---@field modules? string[] Plugin module namespaces to reload during installation.

---@class WeztestInstallSnapshot
---@field wezterm any Previously cached `wezterm` value, if any.
---@field modules table<string, any> Previously cached plugin modules.
---@field namespaces string[] Plugin namespaces managed by this installation.

---@class WeztestLifecycleHooks
---@field uninstall function[] Hooks run whenever this environment is uninstalled.
---@field destroy function[] Hooks run when this environment is destroyed.

---@class WeztestEnvironmentState
---@field installed boolean Whether this environment currently owns the module cache.
---@field destroyed boolean Whether this environment has reached its terminal state.
---@field installation WeztestInstallSnapshot|nil Cache snapshot for the active installation.
---@field hooks WeztestLifecycleHooks Lifecycle hooks owned by this environment.

---@class WeztestEnvironment
---@field wezterm table<string, any> Stable fake module table owned by this environment.
---@field observed WeztestObservations Per-environment fake observations.
---@field controls WeztestControls Test-only per-environment controls.
local Environment = {}
Environment.__index = Environment

---@class WeztestEnvironmentModule
---@field new fun(): WeztestEnvironment Create an isolated test environment.
---@field on_uninstall fun(env: WeztestEnvironment, hook: function)
---@field on_destroy fun(env: WeztestEnvironment, hook: function)
local M = {}

---@type WeztestEnvironment|nil
local active_environment

---@type { __mode: "k" }
local private_state_metatable = { __mode = "k" }

---@type table<WeztestEnvironment, WeztestEnvironmentState>
local private_state = setmetatable({}, private_state_metatable)

---@param module_name string
---@param namespace string
---@return boolean
local function matches_namespace(module_name, namespace)
  return type(module_name) == "string"
    and (
      module_name == namespace
      or module_name:sub(1, #namespace + 1) == namespace .. "."
    )
end

---@param options WeztestInstallOptions|nil
---@return string[]
local function validate_modules(options)
  if options == nil then
    return {}
  end
  assert(type(options) == "table", "install options must be a table")

  local modules = options.modules or {}
  assert(type(modules) == "table", "install modules must be a table")

  local namespaces = {}
  for _, namespace in ipairs(modules) do
    assert(
      type(namespace) == "string" and namespace ~= "",
      "module namespaces must be non-empty strings"
    )
    namespaces[#namespaces + 1] = namespace
  end
  for key in pairs(modules) do
    assert(
      type(key) == "number" and key >= 1 and key % 1 == 0 and key <= #modules,
      "install modules must be a sequence"
    )
  end

  return namespaces
end

---@param module_name string
---@param namespaces string[]
---@return boolean
local function is_in_namespaces(module_name, namespaces)
  for _, namespace in ipairs(namespaces) do
    if matches_namespace(module_name, namespace) then
      return true
    end
  end
  return false
end

---@param namespaces string[]
local function remove_matching_modules(namespaces)
  ---@type table<string, any>
  local loaded = package.loaded
  for module_name in pairs(loaded) do
    if is_in_namespaces(module_name, namespaces) then
      loaded[module_name] = nil
    end
  end
end

---@param hooks function[]
---@return string[]
local function run_hooks(hooks)
  ---@type string[]
  local failures = {}
  for index = #hooks, 1, -1 do
    local ok, failure = pcall(hooks[index])
    if not ok then
      failures[#failures + 1] = tostring(failure)
    end
  end
  return failures
end

---@param failures string[]
---@param new_failures string[]
local function append_failures(failures, new_failures)
  for _, failure in ipairs(new_failures) do
    failures[#failures + 1] = failure
  end
end

---@param operation string
---@param failures string[]
local function report_failures(operation, failures)
  if #failures > 0 then
    error(
      operation
        .. " failed during cleanup hooks:\n"
        .. table.concat(failures, "\n"),
      0
    )
  end
end

---Attach this environment's fake module and clear cached entries in the requested namespaces.
---Only one environment may be installed in a Lua process at a time. A repeated or
---conflicting installation raises an error without changing the active environment.
---@param self WeztestEnvironment
---@param options WeztestInstallOptions|nil
---@return nil
function Environment:install(options)
  local state = assert(private_state[self], "invalid Weztest environment")
  assert(not state.destroyed, "cannot install a destroyed environment")
  assert(not state.installed, "environment is already installed")
  assert(active_environment == nil, "another environment is already installed")

  local namespaces = validate_modules(options)
  ---@type table<string, any>
  local loaded = package.loaded
  ---@type WeztestInstallSnapshot
  local snapshot = {
    wezterm = loaded.wezterm,
    modules = {},
    namespaces = namespaces,
  }

  for module_name, value in pairs(loaded) do
    if is_in_namespaces(module_name, namespaces) then
      snapshot.modules[module_name] = value
    end
  end

  remove_matching_modules(namespaces)
  loaded.wezterm = self.wezterm
  state.installation = snapshot
  state.installed = true
  active_environment = self
end

---Remove modules loaded during installation and restore the previous module cache.
---The fake table and its state remain intact, so this environment can be installed
---again. Calling this method while already uninstalled is harmless.
---@param self WeztestEnvironment
---@return nil
function Environment:uninstall()
  local state = assert(private_state[self], "invalid Weztest environment")
  if not state.installed then
    return
  end

  local snapshot = assert(state.installation, "missing installation snapshot")
  local failures = run_hooks(state.hooks.uninstall)
  state.hooks.uninstall = {}
  ---@type table<string, any>
  local loaded = package.loaded
  remove_matching_modules(snapshot.namespaces)
  loaded.wezterm = snapshot.wezterm
  for module_name, value in pairs(snapshot.modules) do
    loaded[module_name] = value
  end

  state.installation = nil
  state.installed = false
  if active_environment == self then
    active_environment = nil
  end
  report_failures("uninstall", failures)
end

---Destroy this environment permanently, uninstalling it first when active.
---Registered hooks run in reverse order. Cleanup completes before hook errors
---are reported; repeated calls are harmless.
---@param self WeztestEnvironment
---@return nil
function Environment:destroy()
  local state = assert(private_state[self], "invalid Weztest environment")
  if state.destroyed then
    return
  end
  state.destroyed = true

  ---@type string[]
  local failures = {}
  if state.installed then
    local ok, failure = pcall(self.uninstall, self)
    if not ok then
      failures[#failures + 1] = tostring(failure)
    end
  end

  append_failures(failures, run_hooks(state.hooks.destroy))
  state.hooks.destroy = {}
  report_failures("destroy", failures)
end

---Register a cleanup hook for installation resources during `uninstall()`.
---Internal hook for Weztest subsystems, not part of the public environment API.
---@param env WeztestEnvironment
---@param hook function
---@return nil
function M.on_uninstall(env, hook)
  local state = assert(private_state[env], "invalid Weztest environment")
  assert(state.installed, "uninstall hooks require an installed environment")
  assert(type(hook) == "function", "cleanup hook must be a function")
  state.hooks.uninstall[#state.hooks.uninstall + 1] = hook
end

---Register a cleanup hook for environment resources during `destroy()`.
---Internal hook for Weztest subsystems, not part of the public environment API.
---@param env WeztestEnvironment
---@param hook function
---@return nil
function M.on_destroy(env, hook)
  local state = assert(private_state[env], "invalid Weztest environment")
  assert(
    not state.destroyed,
    "cannot register a hook on a destroyed environment"
  )
  assert(type(hook) == "function", "cleanup hook must be a function")
  state.hooks.destroy[#state.hooks.destroy + 1] = hook
end

--[[ Lifecycle state stays outside the environment so callers cannot alter
     installation flags or saved cache entries. The weak keys let discarded,
     uninstalled environments be collected without retaining their state. ]]

---Create a fresh environment with an independent fake `wezterm` module.
---This does not change `package.loaded` or install the fake.
---@return WeztestEnvironment
function M.new()
  ---@type WeztestEnvironment
  local env = {
    wezterm = {},
    observed = {},
    controls = {},
  }
  private_state[env] = {
    installed = false,
    destroyed = false,
    hooks = {
      uninstall = {},
      destroy = {},
    },
  }
  require("weztest.global").attach(env)
  require("weztest.actions").attach(env)
  require("weztest.helpers").attach(env)
  return setmetatable(env, Environment)
end

return M
