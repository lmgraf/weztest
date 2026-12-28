local weztest = require("weztest")

describe("wezterm formatting, logs, and helpers", function()
  test("format joins Text items and ignores style items", function()
    local env = weztest.new()
    local formatted = env.wezterm.format({
      { Foreground = { Color = "#ffffff" } },
      { Text = "界" },
      { Text = "\27[31m" },
      "ResetAttributes",
      { Text = " label" },
    })

    assert.equal("界\27[31m label", formatted)
    env:destroy()
  end)

  test(
    "column_width uses deterministic defaults and exact overrides",
    function()
      local env = weztest.new()

      assert.equal(0, env.wezterm.column_width(""))
      assert.equal(3, env.wezterm.column_width("abc"))
      assert.equal(1, env.wezterm.column_width("●"))
      assert.equal(1, env.wezterm.column_width("○"))
      assert.equal(1, env.wezterm.column_width("·"))
      assert.equal(2, env.wezterm.column_width("界"))

      env.controls.set_column_width("custom label", 9)
      assert.equal(9, env.wezterm.column_width("custom label"))
      assert.equal(6, env.wezterm.column_width("custom"))
      env:destroy()
    end
  )

  test("logs retain levels, argument order, and trailing nil values", function()
    local env = weztest.new()
    env.wezterm.log_info("start", nil, "end")
    env.wezterm.log_warn("warning")
    env.wezterm.log_error("failure", 2)

    assert.equal(3, #env.observed.logs)
    assert.equal("info", env.observed.logs[1].level)
    assert.equal(3, env.observed.logs[1].args.n)
    assert.equal("start", env.observed.logs[1].args[1])
    assert.is_nil(env.observed.logs[1].args[2])
    assert.equal("end", env.observed.logs[1].args[3])
    assert.equal("warn", env.observed.logs[2].level)
    assert.equal("error", env.observed.logs[3].level)
    assert.equal(2, env.observed.logs[3].args.n)
    assert.equal("failure", env.observed.logs[3].args[1])
    assert.equal(2, env.observed.logs[3].args[2])

    env:destroy()
  end)

  test(
    "config builders and reload watch records are environment scoped",
    function()
      local first = weztest.new()
      local second = weztest.new()
      ---@type table<string, any>
      local config = first.wezterm.config_builder()
      config.color_scheme = "Test"
      first.wezterm.add_to_config_reload_watch_list("/config/extra.lua")

      assert.equal("Test", config.color_scheme)
      assert.same({ "/config/extra.lua" }, first.observed.reload_watch_paths)
      assert.same({}, second.observed.reload_watch_paths)
      assert.are_not.equal(config, second.wezterm.config_builder())

      first:destroy()
      second:destroy()
    end
  )

  test(
    "helper attachment preserves shared observation and control fields",
    function()
      local env = weztest.new()
      local other_observation = { count = 1 }
      local other_control = function() end
      local logs = env.observed.logs
      local paths = env.observed.reload_watch_paths
      env.observed.other_module = other_observation
      env.controls.other_module = other_control

      require("weztest.helpers").attach(env)

      assert.equal(other_observation, env.observed.other_module)
      assert.equal(other_control, env.controls.other_module)
      assert.equal(logs, env.observed.logs)
      assert.equal(paths, env.observed.reload_watch_paths)
      env:destroy()
    end
  )
end)
