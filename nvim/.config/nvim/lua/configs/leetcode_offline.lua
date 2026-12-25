-- What leetcode.nvim does when leetcode.com cannot be reached. Its requests raise an error
-- inside plenary's curl then, so whoever waits for the answer waits for good: the menu stays
-- on "Loading..." and every later run is refused with "Runner is busy". Here the failure goes
-- back to the caller as an error it reports, and the sign-in check at the start repeats until
-- there is an answer.
--
-- This reaches into plugin internals; setup is guarded so a plugin update that changes them
-- leaves the requests as the plugin ships them.

local M = {}

local retry_ms = 5000

local function failure(res)
  return { code = res.exit, msg = "Can't reach leetcode.com. Check the network.", unreachable = true }
end

local function report_failures()
  local api = require "leetcode.api.utils"
  local curl = assert(api.curl)

  function api.curl(method, params)
    params = params or {}
    if params.callback then
      params.on_error = vim.schedule_wrap(function(res)
        params.callback(nil, failure(res))
      end)
      return curl(method, params)
    end

    local err
    params.on_error = function(res)
      err = failure(res)
    end
    local out = vim.F.pack_len(pcall(curl, method, params))
    if err then
      return nil, err
    end
    if not out[1] then
      error(out[2], 0)
    end
    return unpack(out, 2, out.n)
  end
end

local function retry_sign_in()
  local auth = require "leetcode.api.auth"
  local user = assert(auth.user)

  function auth.user(cb)
    if not cb then
      return user()
    end
    local told = false
    local function try()
      user(function(res, err)
        if not (err and err.unreachable) then
          return cb(res, err)
        end
        if not told then
          told = true
          require("leetcode.logger").warn "Can't reach leetcode.com. Trying again until it answers..."
        end
        vim.defer_fn(try, retry_ms)
      end)
    end
    try()
  end
end

-- The request modules load only once the plugin's config.setup has run, and the menu makes
-- the first request right after it, so they are extended in between.
function M.setup()
  local config = require "leetcode.config"
  local setup, extended = config.setup, false

  function config.setup(...)
    setup(...)
    if extended then
      return
    end
    extended = true
    for _, extend in ipairs { report_failures, retry_sign_in } do
      local ok, err = pcall(extend)
      if not ok then
        vim.notify("leetcode offline handling not set up: " .. tostring(err), vim.log.levels.WARN)
      end
    end
  end
end

return M
