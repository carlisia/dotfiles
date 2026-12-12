-- "Resume" button (key `r`) on leetcode.nvim's main menu: reopens the problem whose
-- solution file was modified most recently, in that file's language.
--
-- "Most recent" is the newest mtime among solution files in the plugin's storage home
-- (`<id>.<slug>[.<alt>].<ft>`), so it is the problem last saved or first opened, not
-- one merely viewed again without saving.
--
-- The menu page is the module "leetcode-ui.group.page.menu", built once and cached
-- by Lua. The button is rebuilt on every draw of that page so its label names the
-- current last problem. This reaches into plugin internals; setup is guarded so a
-- plugin update that changes them leaves the menu as the plugin ships it.

local M = {}

---@return string|nil name of the newest solution file
local function last_file()
  local dir = require("leetcode.config").storage.home:absolute()
  local best, best_sec, best_nsec
  for name, kind in vim.fs.dir(dir) do
    if kind == "file" and name:match "^%d+%..+%.[^.]+$" then
      local st = vim.uv.fs_stat(dir .. "/" .. name)
      local sec, nsec = st and st.mtime.sec, st and st.mtime.nsec
      if sec and (not best or sec > best_sec or (sec == best_sec and nsec > best_nsec)) then
        best, best_sec, best_nsec = name, sec, nsec
      end
    end
  end
  return best
end

--- Problem and language slug for a solution file name, or nil when unknown.
---@param name string
---@return table|nil problem, string|nil lang
local function resolve(name)
  local config = require "leetcode.config"
  local id, ft = name:match "^(%d+)%..+%.([^.]+)$"

  local problem
  for _, p in ipairs(require("leetcode.cache.problemlist").get()) do
    if tostring(p.frontend_id) == id then
      problem = p
      break
    end
  end

  -- Several languages can share an extension (python/python3); an `alt` segment in the
  -- name tells them apart, otherwise prefer the configured language.
  local lang
  for _, l in ipairs(config.langs) do
    if l.ft == ft then
      local has_alt = l.alt and name:sub(-(#l.alt + #ft + 2)) == ("." .. l.alt .. "." .. ft)
      if has_alt or l.slug == config.lang then
        lang = l.slug
        break
      end
      lang = lang or l.slug
    end
  end

  return problem, lang
end

--- Opens the last problem worked on, as described at the top of this file.
function M.resume()
  local log = require "leetcode.logger"
  local name = last_file()
  if not name then
    log.warn "No LeetCode solution files yet"
    return
  end

  local ok, problem, lang = pcall(resolve, name)
  if not (ok and problem and lang) then
    log.error("Can't resume " .. name .. ": " .. (ok and "unknown problem or language" or problem))
    return
  end

  local q = require "leetcode-ui.question"(problem)
  q.lang = lang
  q:mount()
end

local function label()
  local ok, problem = pcall(function()
    local name = last_file()
    return name and (resolve(name))
  end)
  if ok and problem then
    local text = ("Resume: %s. %s"):format(problem.frontend_id, problem.title)
    -- Menu buttons are 50 columns: icon and space (2), the key (1), one column of gap.
    local max = 46
    if vim.api.nvim_strwidth(text) > max then
      text = vim.fn.strcharpart(text, 0, max - 3) .. "..."
    end
    return text
  end
  return "Resume last problem"
end

local function extend_menu()
  local Button = require "leetcode-ui.lines.button.menu"
  local page = require "leetcode-ui.group.page.menu"

  local group
  for _, item in ipairs(page._.items) do
    if item.class and item.class.name == "LeetMenuButtons" then
      group = item
      break
    end
  end
  assert(group, "menu buttons group not found")

  local function button()
    return Button(label(), {
      icon = "󰑐",
      sc = "r",
      on_press = M.resume,
    })
  end

  table.insert(group._.items, 1, button())

  local draw = page.draw
  page.draw = function(self, ...)
    group._.items[1] = button()
    return draw(self, ...)
  end
end

function M.setup()
  local ok, err = pcall(extend_menu)
  if not ok then
    vim.notify("leetcode resume button not added: " .. tostring(err), vim.log.levels.WARN)
  end
end

return M
