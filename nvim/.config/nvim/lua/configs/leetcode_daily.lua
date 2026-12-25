-- leetcode.nvim's question of the day:
--
-- * A notice shows while it loads, and names the problem once it is open.
-- * A problem that is newer than the saved problem list is looked up in a fresh list.
-- * The main menu has a button for it (key `d`).

local M = {}

local spinner

local function find(slug)
  for _, problem in ipairs(require("leetcode.cache.problemlist").get()) do
    if problem.title_slug == slug then
      return problem
    end
  end
end

local function open(problem)
  if problem.paid_only and not require("leetcode.config").auth.is_premium then
    return nil, ("Today's question, %s, is for premium members"):format(problem.title)
  end
  require "leetcode-ui.question"(problem):mount()
  return ("Today's question: %s. %s"):format(problem.frontend_id, problem.title)
end

-- Runs step, and ends the notice with what it returns: a message, nil and an error, or
-- nothing when the answer is still to come.
local function finish(step, ...)
  local ok, message, err = pcall(step, ...)
  if not ok then
    message, err = nil, "Could not open today's question: " .. tostring(message)
  end
  if message or err then
    if message then
      spinner:success(message)
    else
      require("configs.leetcode_spinner").fail(spinner, err)
    end
    spinner = nil
  end
end

local function open_from_new_list(slug)
  require("leetcode.api.problems").all(function(problems, err)
    finish(function()
      if err then
        return nil, err.msg
      end
      require("leetcode.cache.problemlist").write { data = problems }
      local problem = find(slug)
      if problem then
        return open(problem)
      end
      return nil, ("Today's question, %s, is not in LeetCode's problem list"):format(slug)
    end)
  end)
end

function M.open()
  require("leetcode.utils").auth_guard()
  if spinner then
    return
  end
  spinner = require("leetcode.logger.spinner"):start "Loading today's question"
  local opening = require "configs.leetcode_open"
  -- One request brings the question itself, so opening it needs no second one.
  local query = "query { todayRecord: activeDailyCodingChallengeQuestion { question " .. opening.fields() .. " } }"
  opening.ask(query, nil, function(data, err)
    finish(function()
      if err then
        return nil, err.msg
      end
      local today = data.todayRecord.question
      opening.keep(today)
      local problem = find(today.title_slug)
      if problem then
        return open(problem)
      end
      open_from_new_list(today.title_slug)
    end)
  end)
end

local function replace_command()
  local cmd = require "leetcode.command"
  assert(cmd.qot and cmd.commands.daily)
  cmd.qot = M.open
  cmd.commands.daily[1] = M.open
end

local function add_button()
  local Button = require "leetcode-ui.lines.button.menu"
  for _, item in ipairs(require("leetcode-ui.group.page.menu")._.items) do
    if item.class and item.class.name == "LeetMenuButtons" then
      table.insert(item._.items, 2, Button("Daily", { icon = "󰃭", sc = "d", on_press = M.open }))
      return
    end
  end
  error "menu buttons group not found"
end

function M.setup()
  require "configs.leetcode_extend"("daily question", { replace_command, add_button })
end

return M
