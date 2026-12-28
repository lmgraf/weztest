---@alias WeztestPackedLogArgs { n: integer, [integer]: any }

---@class WeztestLogEntry
---@field level "info"|"warn"|"error"
---@field args WeztestPackedLogArgs

---@class WeztestObservations
---@field logs WeztestLogEntry[]
---@field reload_watch_paths string[]

---@class WeztestControls
---@field set_column_width fun(text: string, width: integer)

---@class WeztestHelpersModule
---@field attach fun(env: WeztestEnvironment)
local M = {}

---@param text string
---@return integer
---Measure the deterministic display width used by the workspace-manager fake.
local function default_column_width(text)
  local width = 0
  for _, codepoint in utf8.codes(text) do
    if codepoint == 0x754C then
      width = width + 2
    elseif codepoint >= 0x20 then
      width = width + 1
    end
  end
  return width
end

---@param state table<string, integer>
---@param text string
---@param width integer
---Set a test-specific display width for one exact string.
local function set_column_width(state, text, width)
  assert(type(text) == "string", "column width text must be a string")
  assert(
    type(width) == "number" and width >= 0 and width % 1 == 0,
    "column width must be a non-negative integer"
  )
  state[text] = width
end

---@param level "info"|"warn"|"error"
---@param logs WeztestLogEntry[]
---@param ... any
---Append one log observation with its original arguments and call order.
local function record_log(level, logs, ...)
  logs[#logs + 1] = {
    level = level,
    args = table.pack(...),
  }
end

---Attach formatting, logging, config, and reload-watch helpers to an environment.
---@param env WeztestEnvironment
function M.attach(env)
  ---@type table<string, integer>
  local column_width_overrides = {}
  local observed = env.observed
  ---@cast observed WeztestObservations
  observed.logs = observed.logs or {}
  observed.reload_watch_paths = observed.reload_watch_paths or {}

  local controls = env.controls
  ---@cast controls WeztestControls
  controls.set_column_width = function(text, width)
    set_column_width(column_width_overrides, text, width)
  end

  ---Join ordered Text items and omit styling items from the output.
  ---@param items table<integer, any>
  ---@return string
  env.wezterm.format = function(items)
    assert(type(items) == "table", "format items must be a table")
    ---@type string[]
    local text_items = {}
    for _, item in ipairs(items) do
      if type(item) == "table" and item.Text ~= nil then
        assert(type(item.Text) == "string", "Text items must contain strings")
        text_items[#text_items + 1] = item.Text
      end
    end
    return table.concat(text_items)
  end

  ---Return a writable config table without validating WezTerm options.
  ---@return table<string, any>
  env.wezterm.config_builder = function()
    return {}
  end

  ---Return a display width, honoring exact-string test overrides first.
  ---@param text string
  ---@return integer
  env.wezterm.column_width = function(text)
    assert(type(text) == "string", "column width text must be a string")
    return column_width_overrides[text] or default_column_width(text)
  end

  ---Record a path that would be watched for config reloads.
  ---@param path string
  ---@return nil
  env.wezterm.add_to_config_reload_watch_list = function(path)
    assert(type(path) == "string", "reload watch path must be a string")
    observed.reload_watch_paths[#observed.reload_watch_paths + 1] = path
  end

  ---Record an info-level log call and its arguments.
  ---@param ... any
  ---@return nil
  env.wezterm.log_info = function(...)
    record_log("info", observed.logs, ...)
  end

  ---Record a warning-level log call and its arguments.
  ---@param ... any
  ---@return nil
  env.wezterm.log_warn = function(...)
    record_log("warn", observed.logs, ...)
  end

  ---Record an error-level log call and its arguments.
  ---@param ... any
  ---@return nil
  env.wezterm.log_error = function(...)
    record_log("error", observed.logs, ...)
  end
end

return M
