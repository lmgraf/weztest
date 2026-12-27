---@class WeztestModule
---@field new fun(): WeztestEnvironment Create an isolated test environment.

---@type WeztestEnvironmentModule
local environment = require("weztest.environment")

---@type WeztestModule
return {
  new = environment.new,
}
