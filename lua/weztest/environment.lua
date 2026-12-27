---@class WeztestInstallOptions
---@field modules? string[] Plugin module namespaces to reload during installation.

---@class WeztestInstallSnapshot
---@field wezterm any Previously cached `wezterm` value, if any.
---@field modules table<string, any> Previously cached plugin modules.
---@field namespaces string[] Plugin namespaces managed by this installation.

---@class WeztestEnvironmentState
---@field installed boolean Whether this environment currently owns the module cache.
---@field installation WeztestInstallSnapshot|nil Cache snapshot for the active installation.

---@class WeztestEnvironment
---@field wezterm table<string, any> Stable fake module table owned by this environment.
local Environment = {}
Environment.__index = Environment

---@class WeztestEnvironmentModule
---@field new fun(): WeztestEnvironment Create an isolated test environment.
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

---Attach this environment's fake module and clear cached entries in the requested namespaces.
---Only one environment may be installed in a Lua process at a time. A repeated or
---conflicting installation raises an error without changing the active environment.
---@param self WeztestEnvironment
---@param options WeztestInstallOptions|nil
---@return nil
function Environment:install(options)
  local state = assert(private_state[self], "invalid Weztest environment")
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
  }
  private_state[env] = {
    installed = false,
  }
  return setmetatable(env, Environment)
end

return M
