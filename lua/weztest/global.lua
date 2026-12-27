---@alias WeztestJsonValue nil|string|number|boolean|table<string|integer, WeztestJsonValue>

---@class WeztestGlobalState
---@field root table<string|integer, WeztestJsonValue>
---@field proxies table<table, boolean>

---@class WeztestGlobalProxyState
---@field state WeztestGlobalState
---@field value table<string|integer, WeztestJsonValue>

---@class WeztestGlobal
---@field attach fun(env: WeztestEnvironment)
local M = {}

---@type table<table, WeztestGlobalProxyState>
local proxy_states = setmetatable({}, { __mode = "k" })

---@param value WeztestJsonValue
---@param active table<table, boolean>
---@return WeztestJsonValue
---Copy a value after validating its recursive JSON-compatible table shape.
local function copy_json_value(value, active)
  local value_type = type(value)
  if
    value_type == "nil"
    or value_type == "string"
    or value_type == "boolean"
  then
    return value
  end
  if value_type == "number" then
    assert(
      value == value and value ~= math.huge and value ~= -math.huge,
      "GLOBAL numbers must be finite"
    )
    return value
  end
  assert(value_type == "table", "GLOBAL values must be JSON-like")
  assert(getmetatable(value) == nil, "GLOBAL tables cannot have metatables")
  assert(not active[value], "GLOBAL tables cannot contain cycles")

  active[value] = true
  ---@type table<string|integer, WeztestJsonValue>
  local result = {}
  local count, largest_index = 0, 0
  local has_string_key, has_number_key = false, false
  for key in pairs(value) do
    if type(key) == "string" then
      has_string_key = true
    elseif type(key) == "number" and key >= 1 and key % 1 == 0 then
      has_number_key = true
      largest_index = math.max(largest_index, key)
    else
      error(
        "GLOBAL table keys must be strings or positive integer array indices",
        0
      )
    end
    count = count + 1
  end
  assert(
    not (has_string_key and has_number_key),
    "GLOBAL tables cannot mix object keys and array indices"
  )
  if has_number_key then
    assert(count == largest_index, "GLOBAL arrays cannot contain holes")
  end
  for key, item in pairs(value) do
    result[key] = copy_json_value(item, active)
  end
  active[value] = nil
  return result
end

---@param value WeztestJsonValue
---@return WeztestJsonValue
---Copy one assignable GLOBAL value without retaining caller-owned tables.
local function copy_value(value)
  return copy_json_value(value, {})
end

---@param state WeztestGlobalState
---@param value table<string|integer, WeztestJsonValue>
---@return table<string|integer, WeztestJsonValue>
---Create an indexable table proxy for one GLOBAL object or array.
local function new_proxy(state, value)
  local proxy = {}
  state.proxies[proxy] = true
  proxy_states[proxy] = { state = state, value = value }
  setmetatable(proxy, {
    ---Read a field and wrap nested tables in their own proxies.
    __index = function(object, key)
      local current = proxy_states[object]
      if not current then
        return nil
      end
      local item = current.value[key]
      if type(item) == "table" then
        return new_proxy(current.state, item)
      end
      return item
    end,
    ---Validate and copy an assignment, rolling back invalid table shapes.
    __newindex = function(object, key, item)
      local current =
        assert(proxy_states[object], "GLOBAL proxy is no longer active")
      assert(
        type(key) == "string"
          or (type(key) == "number" and key >= 1 and key % 1 == 0),
        "GLOBAL keys must be strings or positive integer array indices"
      )
      local previous = current.value[key]
      current.value[key] = copy_value(item)
      local ok, failure = pcall(copy_value, current.value)
      if not ok then
        current.value[key] = previous
        error(failure, 0)
      end
    end,
  })
  return proxy
end

---Attach an isolated GLOBAL store and proxy to an environment's fake module.
---@param env WeztestEnvironment
function M.attach(env)
  ---@type WeztestGlobalState
  local state = {
    root = {},
    proxies = {},
  }
  env.wezterm.GLOBAL = new_proxy(state, state.root)
  local environment = require("weztest.environment")
  ---Clear the store and remove proxy behavior when this environment is destroyed.
  environment.on_destroy(env, function()
    for proxy in pairs(state.proxies) do
      proxy_states[proxy] = nil
      setmetatable(proxy, nil)
      state.proxies[proxy] = nil
    end
    for key in pairs(state.root) do
      state.root[key] = nil
    end
  end)
end

return M
