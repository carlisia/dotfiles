-- A random problem to solve: one that is not solved yet and that the account may open, drawn
-- from the saved problem list. `:Leet random` takes difficulty= and status= to draw from others.
-- With tags=, which the saved list does not hold, LeetCode draws.

local M = {}

local draws = 5

local function describe(opts)
  local parts = {}
  for _, name in ipairs { "difficulty", "status", "tags" } do
    if opts[name] then
      parts[#parts + 1] = name .. "=" .. table.concat(opts[name], ",")
    end
  end
  return #parts > 0 and " with " .. table.concat(parts, " ") or " left to solve"
end

local function may_open(problem)
  return not problem.paid_only or require("leetcode.config").auth.is_premium
end

local function open(problem)
  require "leetcode-ui.question"(problem):mount()
end

--- The problems a draw chooses from.
---@param problems table[]
---@param opts { difficulty?: string[], status?: string[] }
---@return table[]
function M.candidates(problems, opts)
  local status = opts.status or { "todo", "notac" }
  return vim.tbl_filter(function(problem)
    return may_open(problem)
      and vim.tbl_contains(status, problem.status)
      and (not opts.difficulty or vim.tbl_contains(opts.difficulty, problem.difficulty:lower()))
  end, problems)
end

local function draw_by_topic(opts, problems)
  local api = require "leetcode.api.utils"
  local status = { ac = "AC", notac = "TRIED", todo = "NOT_STARTED" }
  local variables = {
    categorySlug = "algorithms",
    filters = {
      tags = opts.tags,
      status = status[(opts.status or { "todo" })[1]],
      difficulty = opts.difficulty and opts.difficulty[1]:upper(),
    },
  }
  local by_slug = {}
  for _, problem in ipairs(problems) do
    by_slug[problem.title_slug] = problem
  end

  local function draw(left)
    api.query(require("leetcode.api.queries").random_question, variables, {
      callback = function(res, err)
        if err then
          return require("leetcode.logger").err(err)
        end
        local drawn = res.data and res.data.randomQuestion
        if type(drawn) ~= "table" or left == 0 then
          return require("leetcode.logger").warn("No problem found" .. describe(opts))
        end
        local problem = by_slug[drawn.title_slug]
        if problem and may_open(problem) then
          return open(problem)
        end
        draw(left - 1)
      end,
    })
  end
  draw(draws)
end

---@param opts? { difficulty?: string[], status?: string[], tags?: string[] }
function M.open(opts)
  require("leetcode.utils").auth_guard()
  opts = opts or {}
  local problems = require("leetcode.cache.problemlist").get()
  if opts.tags then
    return draw_by_topic(opts, problems)
  end
  local from = M.candidates(problems, opts)
  if #from == 0 then
    return require("leetcode.logger").warn("No problem" .. describe(opts))
  end
  open(from[vim.fn.rand() % #from + 1])
end

function M.setup()
  require "configs.leetcode_extend"("random problem", {
    function()
      local cmd = require "leetcode.command"
      assert(cmd.random_question and cmd.commands.random)
      cmd.random_question = M.open
      cmd.commands.random[1] = M.open
    end,
  })
end

return M
