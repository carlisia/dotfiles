-- Sign-in helpers for leetcode.nvim:
--
-- * an "Open leetcode.com" button (key `o`) on the plugin's Sign in page, opening the
--   site in the browser the import reads from, so a fresh login lands there;
-- * an "Import cookie from browser" button (key `i`) on the same page and
--   a :LeetCookieImport [browser] command, both running scripts/leetcode-cookie.py to
--   read the cookie from a local browser and handing it to the plugin's cookie.set;
-- * the manual "how to get the cookie" steps, drawn under the buttons;
-- * a pointer to the import in the error for a cookie that has expired.
--
-- The page is the module "leetcode-ui.group.page.signin", built once when first
-- required and cached by Lua, so changing it after setup() changes what the menu
-- draws. This reaches into plugin internals; every step is guarded so a plugin
-- update that changes them leaves the page as the plugin ships it.

local M = {}

local browsers = { "edge", "chrome", "brave", "arc" }

-- browser -> macOS application name, for `open -a`
local apps = {
  edge = "Microsoft Edge",
  chrome = "Google Chrome",
  brave = "Brave Browser",
  arc = "Arc",
}

local url = "https://leetcode.com/"

--- Browser the `o` and `i` buttons and :LeetCookieImport use when none is given.
M.browser = "edge"

local script = vim.fn.stdpath "config" .. "/scripts/leetcode-cookie.py"

--- Reads the leetcode.com cookie from `browser` and signs leetcode.nvim in with it.
---@param browser? string one of `browsers`; defaults to M.browser
function M.import(browser)
  browser = browser or M.browser
  local log = require "leetcode.logger"
  log.info("Reading LeetCode cookie from " .. browser .. "...")

  vim.system({ script, "--browser", browser }, { text = true }, function(res)
    vim.schedule(function()
      if res.code ~= 0 then
        log.error("Cookie import failed: " .. vim.trim(res.stderr or ""))
        return
      end
      local err = require("leetcode.cache.cookie").set(vim.trim(res.stdout))
      if err then
        log.error("Sign-in failed: " .. err)
        return
      end
      log.info "Sign-in successful"
      require("leetcode.command").start_user_session()
    end)
  end)
end

--- Opens leetcode.com in `browser`, so signing in there gives the import a cookie.
---@param browser? string one of `browsers`; defaults to M.browser
function M.open_site(browser)
  browser = browser or M.browser
  vim.system({ "open", "-a", apps[browser], url }, { text = true }, function(res)
    if res.code ~= 0 then
      vim.schedule(function()
        require("leetcode.logger").error("Could not open " .. url .. ": " .. vim.trim(res.stderr or ""))
      end)
    end
  end)
end

local function steps()
  return {
    { "Press 'o' to sign in at leetcode.com in " .. M.browser .. ",", "Title" },
    { "then press 'i' to import the cookie from it", "Title" },
    { "" },
    { "How to get the cookie by hand", "Title" },
    { "" },
    { "1. Sign in at leetcode.com in your browser" },
    { "2. Open DevTools (Cmd+Opt+I) -> Network tab" },
    { "3. Reload, filter by 'graphql', click a request" },
    { "4. Headers -> Request Headers -> copy 'Cookie' value" },
    { "   (Request 'Cookie', NOT response 'set-cookie')", "WarningMsg" },
    { "5. Press 's' above and paste it" },
    { "" },
    { "It must contain csrftoken=... and LEETCODE_SESSION=..." },
  }
end

local function extend_page()
  local Group = require "leetcode-ui.group"
  local Button = require "leetcode-ui.lines.button.menu"
  local Buttons = require "leetcode-ui.group.buttons.menu"
  local page = require "leetcode-ui.group.page.signin"

  local open = Button("Open leetcode.com", {
    icon = "󰏌",
    sc = "o",
    on_press = function()
      M.open_site()
    end,
  })

  local import = Button("Import cookie from browser", {
    icon = "󰖟",
    sc = "i",
    on_press = function()
      M.import()
    end,
  })

  -- Put the buttons right under "Sign in (By Cookie)" when the plugin's buttons group
  -- is where we expect it; otherwise give them a group of their own.
  local placed = false
  for _, item in ipairs(page._.items) do
    if item.class and item.class.name == "LeetMenuButtons" then
      table.insert(item._.items, 2, open)
      table.insert(item._.items, 3, import)
      placed = true
      break
    end
  end
  if not placed then
    page:insert(Buttons { open, import })
  end

  local help = Group({}, { hl = "Comment" })
  for _, step in ipairs(steps()) do
    help:append(step[1], step[2]):endl()
  end
  page:insert(help)
end

local waiting

--- Runs an Ex command when LeetCode next signs in. A later call replaces an earlier one.
---@param command string
function M.once_signed_in(command)
  waiting = command
end

local function run_waiting()
  local cmd = require "leetcode.command"
  local start = assert(cmd.start_user_session)
  function cmd.start_user_session()
    start()
    local command = waiting
    waiting = nil
    if command then
      vim.cmd(command)
    end
  end
end

local function explain_expired()
  local api = require "leetcode.api.utils"
  local check = assert(api.check_err)
  function api.check_err(err)
    err = check(err)
    if err and (err.status == 401 or err.status == 403) then
      err.msg = err.msg .. ". <leader>Lk signs in again with the cookie from " .. M.browser
    end
    return err
  end
end

---@param opts? { browser?: string }
function M.setup(opts)
  M.browser = (opts and opts.browser) or M.browser

  vim.api.nvim_create_user_command("LeetCookieImport", function(cmd)
    M.import(cmd.args ~= "" and cmd.args or nil)
  end, {
    nargs = "?",
    complete = function()
      return browsers
    end,
    desc = "Sign leetcode.nvim in with the cookie from a local browser",
  })

  local ok, err = pcall(extend_page)
  if not ok then
    vim.notify("leetcode sign-in page not extended: " .. tostring(err), vim.log.levels.WARN)
  end
  require "configs.leetcode_extend"("sign-in", { run_waiting, explain_expired })
end

return M
