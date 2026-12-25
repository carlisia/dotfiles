-- Bringing back the code last submitted to LeetCode, with a notice while it loads that ends in
-- what happened. The solution is replaced only when it is as it was when this was asked for:
-- code typed while the answer was on its way stays.

local M = {}

local loading = false

local function normal(code)
  return vim.trim((code:gsub("\r\n", "\n")))
end

---@return string|nil code of the solution, nil when its problem is closed or its tags are gone
local function current(question)
  if not vim.api.nvim_buf_is_valid(question.bufnr) then
    return nil
  end
  local range = question:editor_section_range "code"
  return range.complete and table.concat(range.lines, "\n", range.start_i, range.end_i) or nil
end

-- Returns a message, or nil and an error.
local function replace(question, asked, res, err)
  if err then
    if err.status == 404 then
      return nil, ("Nothing submitted in %s for this question yet"):format(question.lang)
    end
    return nil, err.msg
  end
  if type(res) ~= "table" or type(res.code) ~= "string" then
    return nil, "LeetCode sent no code for your last submission"
  end
  local now = current(question)
  if not now then
    return nil, "No place for your last submission: the question is closed, or its @leet lines are gone"
  end
  if normal(now) == normal(res.code) then
    return "Your code is the same as your last submission"
  end
  if now ~= asked then
    return nil, "Last submission not brought back: your code changed while it loaded. Ask again to replace it"
  end
  -- Setting 'undolevels' starts a new undo step, apart from what was typed just before.
  vim.bo[question.bufnr].undolevels = vim.bo[question.bufnr].undolevels
  question:editor_section_replace(normal(res.code), "code")
  return "Last submission brought back. Undo (u) returns the code you had"
end

function M.bring_back()
  local utils = require "leetcode.utils"
  utils.auth_guard()
  local question = utils.curr_question()
  if not question or loading then
    return
  end
  loading = true
  local asked = current(question)
  local spinner = require("leetcode.logger.spinner"):start "Loading your last submission"
  require("leetcode.api.question").latest_submission(question.q.id, question.lang, function(res, err)
    loading = false
    local ok, message, problem = pcall(replace, question, asked, res, err)
    if ok and message then
      spinner:success(message)
    else
      require("configs.leetcode_spinner").fail(spinner, ok and problem or tostring(message))
    end
  end)
end

function M.setup()
  require "configs.leetcode_extend"("last submission", {
    function()
      local cmd = require "leetcode.command"
      assert(cmd.last_submit and cmd.commands.last_submit)
      cmd.last_submit = M.bring_back
      cmd.commands.last_submit[1] = M.bring_back
    end,
  })
end

return M
