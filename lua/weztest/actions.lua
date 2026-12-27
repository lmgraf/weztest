---@alias WeztestActionParams table<string|integer, any>
---@alias WeztestActionValue table<string, boolean|string|WeztestActionParams>
---@alias WeztestActionConstructor fun(params: WeztestActionParams): WeztestActionValue

---@class WeztestActionState
---@field handlers table<string, function[]>
---@field callback_id integer
---@field cleanup_registered boolean

---@class WeztestActionModule
---@field attach fun(env: WeztestEnvironment)
local M = {}

---@type table<string, boolean>
local unit_action_names = {
  PopKeyTable = true,
  CloseCurrentPane = true,
  CloseCurrentTab = true,
}

---Create a constructor that stores parameters under the action's name.
---@param name string
---@return WeztestActionConstructor
local function make_action_constructor(name)
  ---Construct an action value with the supplied parameter object.
  ---@param params WeztestActionParams
  ---@return WeztestActionValue
  return function(params)
    assert(type(params) == "table", "action parameters must be a table")
    return { [name] = params }
  end
end

---Create a dynamic action collection with direct unit values and constructors.
---@return table<string, WeztestActionValue|WeztestActionConstructor>
local function make_action_collection()
  ---@type table<string, WeztestActionValue>
  local unit_actions = {}
  for name in pairs(unit_action_names) do
    unit_actions[name] = { [name] = true }
  end
  ---@type table<string, WeztestActionConstructor>
  local constructors = {}
  ---@type table<string, WeztestActionValue|WeztestActionConstructor>
  local actions = {}
  setmetatable(actions, {
    ---Return a known unit action or a cached named action constructor.
    __index = function(_, name)
      if type(name) ~= "string" then
        return nil
      end
      local unit_action_value = unit_actions[name]
      if unit_action_value then
        return unit_action_value
      end
      local constructor = constructors[name]
      if not constructor then
        constructor = make_action_constructor(name)
        constructors[name] = constructor
      end
      return constructor
    end,
  })
  return actions
end

---Register one uninstall hook to clear all handlers for the current install.
---@param env WeztestEnvironment
---@param state WeztestActionState
local function ensure_cleanup(env, state)
  if state.cleanup_registered then
    return
  end
  local environment = require("weztest.environment")
  ---Discard the installation's event handlers when it is uninstalled.
  environment.on_uninstall(env, function()
    state.handlers = {}
    state.cleanup_registered = false
  end)
  state.cleanup_registered = true
end

---Append a handler to an event's ordered handler list.
---@param env WeztestEnvironment
---@param state WeztestActionState
---@param name string
---@param callback function
local function register_handler(env, state, name, callback)
  assert(type(name) == "string", "event name must be a string")
  assert(type(callback) == "function", "event handler must be a function")
  ensure_cleanup(env, state)
  local handlers = state.handlers[name]
  if not handlers then
    handlers = {}
    state.handlers[name] = handlers
  end
  handlers[#handlers + 1] = callback
end

---Attach the action constructors and event API to an environment's fake module.
---@param env WeztestEnvironment
function M.attach(env)
  ---@type WeztestActionState
  local state = {
    handlers = {},
    callback_id = 0,
    cleanup_registered = false,
  }
  env.wezterm.action = make_action_collection()

  ---Register an event callback for the current installation.
  ---@param name string
  ---@param callback function
  ---@return nil
  env.wezterm.on = function(name, callback)
    register_handler(env, state, name, callback)
  end

  ---Emit an event in registration order, stopping on the first false result.
  ---@param name string
  ---@param ... any
  ---@return boolean
  env.wezterm.emit = function(name, ...)
    assert(type(name) == "string", "event name must be a string")
    local handlers = state.handlers[name]
    if not handlers then
      return true
    end
    local arguments = table.pack(...)
    for _, callback in ipairs(handlers) do
      if callback(table.unpack(arguments, 1, arguments.n)) == false then
        return false
      end
    end
    return true
  end

  ---Register a callback and return its unique `EmitEvent` action value.
  ---@param callback function
  ---@return WeztestActionValue
  env.wezterm.action_callback = function(callback)
    assert(type(callback) == "function", "action callback must be a function")
    state.callback_id = state.callback_id + 1
    local event_name =
      string.format("weztest.action_callback.%d", state.callback_id)
    register_handler(env, state, event_name, callback)
    return { EmitEvent = event_name }
  end
end

return M
