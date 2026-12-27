local weztest = require("weztest")

describe("wezterm actions and events", function()
  test("constructs named actions and exposes known unit values", function()
    local env = weztest.new()
    local action = env.wezterm.action

    assert.same(
      { SwitchToWorkspace = { name = "docs" } },
      action.SwitchToWorkspace({ name = "docs" })
    )
    assert.same({ PopKeyTable = true }, action.PopKeyTable)
    assert.same({ CloseCurrentPane = true }, action.CloseCurrentPane)
    assert.same({ CloseCurrentTab = true }, action.CloseCurrentTab)
    assert.same(
      { UnlistedAction = { value = 1 } },
      action.UnlistedAction({ value = 1 })
    )
    local other = weztest.new()
    assert.are_not.equal(action.PopKeyTable, other.wezterm.action.PopKeyTable)

    other:destroy()
    env:destroy()
  end)

  test(
    "dispatches handlers in order and preserves trailing nil arguments",
    function()
      local env = weztest.new()
      ---@type table<integer, table<integer, string|number|nil>>
      local calls = {}
      env:install()

      env.wezterm.on("sample", function(...)
        local arguments = table.pack(...)
        calls[#calls + 1] = { "first", arguments.n, arguments[1] }
      end)
      env.wezterm.on("sample", function(...)
        local arguments = table.pack(...)
        calls[#calls + 1] = { "stop", arguments.n, arguments[3] }
        return false
      end)
      env.wezterm.on("sample", function()
        calls[#calls + 1] = { "late" }
      end)

      assert.is_false(env.wezterm.emit("sample", "value", nil, nil))
      assert.same({ { "first", 3, "value" }, { "stop", 3, nil } }, calls)
      assert.is_true(env.wezterm.emit("missing"))

      env:destroy()
    end
  )

  test(
    "clears event handlers on uninstall and allows fresh registration",
    function()
      local env = weztest.new()
      local calls = 0
      env:install()
      env.wezterm.on("lifecycle", function()
        calls = calls + 1
      end)
      assert.is_true(env.wezterm.emit("lifecycle"))
      assert.equal(1, calls)

      env:uninstall()
      assert.is_true(env.wezterm.emit("lifecycle"))
      assert.equal(1, calls)

      env:install()
      env.wezterm.on("lifecycle", function()
        calls = calls + 10
      end)
      assert.is_true(env.wezterm.emit("lifecycle"))
      assert.equal(11, calls)
      env:destroy()
    end
  )

  test("clears fresh handlers after a second install and uninstall", function()
    local env = weztest.new()
    local calls = 0
    env:install()
    env.wezterm.on("second-install", function()
      calls = calls + 1
    end)
    env:uninstall()

    env:install()
    env.wezterm.on("second-install", function()
      calls = calls + 1
    end)
    env:uninstall()

    assert.is_true(env.wezterm.emit("second-install"))
    assert.equal(0, calls)
    env:destroy()
  end)

  test(
    "does not retain a handler when registration is attempted uninstalled",
    function()
      local env = weztest.new()
      local calls = 0
      assert.has_error(function()
        env.wezterm.on("before-install", function()
          calls = calls + 1
        end)
      end)

      env:install()
      assert.is_true(env.wezterm.emit("before-install"))
      assert.equal(0, calls)
      env:destroy()
    end
  )

  test("action callbacks emit unique installation-scoped events", function()
    local env = weztest.new()
    ---@type { n: integer, [integer]: any }|nil
    local received
    env:install()

    local first = env.wezterm.action_callback(function(...)
      received = table.pack(...)
    end)
    local second = env.wezterm.action_callback(function() end)
    assert.are_not.equal(first.EmitEvent, second.EmitEvent)
    assert.is_true(env.wezterm.emit(first.EmitEvent, "window", nil, "pane"))
    assert.equal(3, received.n)
    assert.equal("window", received[1])
    assert.is_nil(received[2])
    assert.equal("pane", received[3])

    env:uninstall()
    received = nil
    assert.is_true(env.wezterm.emit(first.EmitEvent, "ignored"))
    assert.is_nil(received)
    env:destroy()
  end)
end)
