local weztest = require("weztest")

describe("wezterm.GLOBAL", function()
  test("is an empty indexable table proxy isolated per environment", function()
    local first = weztest.new()
    local second = weztest.new()

    assert.is_table(first.wezterm.GLOBAL)
    assert.is_nil(first.wezterm.GLOBAL.workspace)
    first.wezterm.GLOBAL.workspace = "docs"
    assert.equal("docs", first.wezterm.GLOBAL.workspace)
    assert.is_nil(second.wezterm.GLOBAL.workspace)

    first:destroy()
    second:destroy()
  end)

  test(
    "copies assigned JSON-like tables and supports nested writes and deletion",
    function()
      local env = weztest.new()
      local assigned =
        { workspace = { name = "docs" }, items = { "one", "two" } }

      env.wezterm.GLOBAL.settings = assigned
      assigned.workspace.name = "changed outside"
      assert.equal("docs", env.wezterm.GLOBAL.settings.workspace.name)

      env.wezterm.GLOBAL.settings.workspace.name = "notes"
      assert.equal("notes", env.wezterm.GLOBAL.settings.workspace.name)
      env.wezterm.GLOBAL.settings.items[2] = "updated"
      assert.equal("updated", env.wezterm.GLOBAL.settings.items[2])
      env.wezterm.GLOBAL.settings.workspace = nil
      assert.is_nil(env.wezterm.GLOBAL.settings.workspace)

      env:destroy()
    end
  )

  test("rejects values that cannot be represented as JSON", function()
    local env = weztest.new()
    local cyclic = {}
    cyclic.self = cyclic

    assert.has_error(function()
      env.wezterm.GLOBAL.value = function() end
    end)
    assert.has_error(function()
      env.wezterm.GLOBAL.value = cyclic
    end)
    assert.has_error(function()
      env.wezterm.GLOBAL.value = { [false] = "invalid key" }
    end)
    assert.has_error(function()
      env.wezterm.GLOBAL.value = { [1] = "one", [3] = "three" }
    end)
    assert.has_error(function()
      env.wezterm.GLOBAL.value = { label = "object field" }
      env.wezterm.GLOBAL.value[1] = "array field"
    end)
    assert.equal("object field", env.wezterm.GLOBAL.value.label)

    env:destroy()
  end)

  test(
    "persists through reinstall and clears proxy behavior on destroy",
    function()
      local previous = package.loaded.wezterm
      local env = weztest.new()
      env.wezterm.GLOBAL.workspace = { name = "docs" }
      local root_proxy = env.wezterm.GLOBAL
      local nested_proxy = env.wezterm.GLOBAL.workspace
      env:install()
      env:uninstall()
      assert.equal("docs", env.wezterm.GLOBAL.workspace.name)
      env:install()
      assert.equal(env.wezterm, require("wezterm"))
      env:uninstall()

      env:destroy()
      assert.is_nil(debug.getmetatable(root_proxy))
      assert.is_nil(debug.getmetatable(nested_proxy))
      assert.is_nil(root_proxy.workspace)
      assert.is_nil(nested_proxy.name)
      assert.equal(previous, package.loaded.wezterm)
    end
  )
end)
