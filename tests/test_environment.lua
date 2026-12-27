local original_wezterm_at_require = package.loaded.wezterm
local weztest = require("weztest")

describe("weztest environment", function()
  test("require does not install wezterm", function()
    assert.equal(original_wezterm_at_require, package.loaded.wezterm)
  end)

  test("new creates isolated fake modules", function()
    local original_wezterm = package.loaded.wezterm
    local original_plugin = package.loaded.weztest_fixture

    local first = weztest.new()
    local second = weztest.new()

    assert.is_table(first.wezterm)
    assert.is_table(second.wezterm)
    assert.are_not.equal(first.wezterm, second.wezterm)
    assert.equal(original_wezterm, package.loaded.wezterm)
    assert.equal(original_plugin, package.loaded.weztest_fixture)
  end)

  test("uninstall restores the previous wezterm module", function()
    local previous = package.loaded.wezterm
    ---@type table<string, boolean>
    local prior = { original = true }
    package.loaded.wezterm = prior

    local env = weztest.new()
    env:install()
    assert.equal(env.wezterm, require("wezterm"))

    env:uninstall()
    assert.equal(prior, package.loaded.wezterm)
    assert.has_no_error(function()
      env:uninstall()
    end)

    package.loaded.wezterm = previous
  end)

  test("uninstall restores an absent wezterm module", function()
    local previous = package.loaded.wezterm
    package.loaded.wezterm = nil

    local env = weztest.new()
    env:install()
    assert.equal(env.wezterm, package.loaded.wezterm)
    env:uninstall()

    assert.is_nil(package.loaded.wezterm)
    package.loaded.wezterm = previous
  end)

  test("install clears and restores only listed namespaces", function()
    local previous_root = package.loaded.weztest_fixture
    local previous_child = package.loaded["weztest_fixture.settings"]
    local previous_extra = package.loaded.weztest_fixture_extra
    ---@type table<string, string>
    local original_root = { source = "before" }
    ---@type table<string, string>
    local original_child = { source = "before" }
    ---@type table<string, string>
    local untouched = { source = "keep" }
    package.loaded.weztest_fixture = original_root
    package.loaded["weztest_fixture.settings"] = original_child
    package.loaded.weztest_fixture_extra = untouched

    local env = weztest.new()
    env:install({ modules = { "weztest_fixture" } })
    assert.is_nil(package.loaded.weztest_fixture)
    assert.is_nil(package.loaded["weztest_fixture.settings"])
    assert.equal(untouched, package.loaded.weztest_fixture_extra)

    ---@type table<string, boolean>
    local loaded_during_install = {}
    package.loaded["weztest_fixture.runtime"] = loaded_during_install
    env:uninstall()

    assert.equal(original_root, package.loaded.weztest_fixture)
    assert.equal(original_child, package.loaded["weztest_fixture.settings"])
    assert.is_nil(package.loaded["weztest_fixture.runtime"])
    assert.equal(untouched, package.loaded.weztest_fixture_extra)

    package.loaded.weztest_fixture = previous_root
    package.loaded["weztest_fixture.settings"] = previous_child
    package.loaded.weztest_fixture_extra = previous_extra
  end)

  test("install rejects repeated and conflicting installs", function()
    local previous = package.loaded.wezterm
    local first = weztest.new()
    local second = weztest.new()

    first:install()
    assert.has_error(function()
      first:install()
    end)
    assert.has_error(function()
      second:install()
    end)
    assert.equal(first.wezterm, package.loaded.wezterm)

    first:uninstall()
    package.loaded.wezterm = previous
  end)

  test("reinstall preserves fake state", function()
    local previous = package.loaded.wezterm
    local env = weztest.new()
    env.wezterm.marker = "kept"

    env:install()
    env:uninstall()
    env:install()
    assert.equal("kept", env.wezterm.marker)
    assert.equal(env.wezterm, package.loaded.wezterm)
    env:uninstall()
    package.loaded.wezterm = previous
  end)

  test("destroy uninstalls an active environment", function()
    local previous = package.loaded.wezterm
    local env = weztest.new()
    env:install()

    env:destroy()
    assert.equal(previous, package.loaded.wezterm)
    assert.has_error(function()
      env:install()
    end)
    env:destroy()
    package.loaded.wezterm = previous
  end)

  test("destroy is terminal for an uninstalled environment", function()
    local env = weztest.new()

    env:destroy()
    env:destroy()
    assert.has_error(function()
      env:install()
    end)
  end)

  test("runs hooks at their lifecycle boundaries", function()
    local environment = require("weztest.environment")
    local previous = package.loaded.wezterm
    local env = weztest.new()
    ---@type string[]
    local calls = {}

    environment.on_destroy(env, function()
      calls[#calls + 1] = "destroy"
    end)
    env:install()
    environment.on_uninstall(env, function()
      calls[#calls + 1] = "uninstall"
    end)
    env:uninstall()
    assert.same({ "uninstall" }, calls)

    env:destroy()
    assert.same({ "uninstall", "destroy" }, calls)
    assert.equal(previous, package.loaded.wezterm)
  end)

  test("registering hooks enforces lifecycle boundaries", function()
    local environment = require("weztest.environment")
    local uninstalled = weztest.new()
    local destroyed = weztest.new()
    destroyed:destroy()

    assert.has_error(function()
      environment.on_uninstall(uninstalled, function() end)
    end)
    assert.has_error(function()
      environment.on_destroy(destroyed, function() end)
    end)
  end)

  test(
    "destroy runs cleanup hooks and restores the cache before reporting errors",
    function()
      local environment = require("weztest.environment")
      local previous = package.loaded.wezterm
      local env = weztest.new()
      ---@type string[]
      local calls = {}

      env:install()
      environment.on_uninstall(env, function()
        calls[#calls + 1] = "install-first"
        error("uninstall hook failed")
      end)
      environment.on_uninstall(env, function()
        calls[#calls + 1] = "install-second"
      end)
      environment.on_destroy(env, function()
        calls[#calls + 1] = "environment-first"
        error("destroy hook failed")
      end)
      environment.on_destroy(env, function()
        calls[#calls + 1] = "environment-second"
      end)

      local ok = pcall(function()
        env:destroy()
      end)
      assert.is_false(ok)
      assert.same({
        "install-second",
        "install-first",
        "environment-second",
        "environment-first",
      }, calls)
      assert.equal(previous, package.loaded.wezterm)
      assert.has_no_error(function()
        env:destroy()
      end)
      package.loaded.wezterm = previous
    end
  )
end)
