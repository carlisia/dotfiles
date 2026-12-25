-- leetcode.nvim's console, where a solution is run and submitted:
--
-- * Test cases that were changed are kept per problem, in "testcases" in the plugin's cache
--   folder, and are there when the problem is opened again. Reset brings back LeetCode's.
-- * Errors of a submission name the line in the editor. LeetCode counts from the first line it
--   was sent, which is below the file's header; the plugin makes up for that only in a run.
--
-- This reaches into plugin internals; setup is guarded so a plugin update that changes them
-- leaves the console as the plugin ships it.

local M = {}

local function saved_file(testcase)
  local dir = require("leetcode.config").storage.cache:absolute() .. "/testcases"
  return dir, dir .. "/" .. testcase.console.question.q.title_slug .. ".txt"
end

local function save(testcase)
  local dir, file = saved_file(testcase)
  local lines = vim.api.nvim_buf_get_lines(testcase.bufnr, 0, -1, false)
  local text = vim.trim(table.concat(lines, "\n"))
  if text == "" or text == table.concat(testcase.console.question.q.testcase_list, "\n\n") then
    vim.uv.fs_unlink(file)
  else
    vim.fn.mkdir(dir, "p")
    vim.fn.writefile(vim.split(text, "\n"), file)
  end
end

local function keep_testcases()
  local Testcase = require "leetcode-ui.popup.console.testcase"
  local populate, append = assert(Testcase.populate), assert(Testcase.append)
  local reset, autocmds = assert(Testcase.reset), assert(Testcase.autocmds)

  function Testcase:populate()
    populate(self)
    local _, file = saved_file(self)
    if vim.uv.fs_stat(file) then
      vim.api.nvim_buf_set_lines(self.bufnr, 0, -1, false, vim.fn.readfile(file))
    end
    return self:draw_extmarks()
  end

  function Testcase:append(input)
    append(self, input)
    save(self)
  end

  function Testcase:reset()
    local _, file = saved_file(self)
    vim.uv.fs_unlink(file)
    reset(self)
  end

  function Testcase:autocmds()
    autocmds(self)
    self:on("BufLeave", function()
      save(self)
    end)
  end
end

local function shift_lines()
  local Result = require "leetcode-ui.popup.console.result"
  local handle = assert(Result.handle)

  function Result:handle(item)
    local range = self.console.question:editor_section_range "code"
    if item._.submission and range.start_i then
      for _, field in ipairs { "full_compile_error", "full_runtime_error" } do
        if type(item[field]) == "string" then
          item[field] = item[field]:gsub("Line (%d+):", function(line)
            return ("Line %d:"):format(line + range.start_i - 1)
          end)
        end
      end
    end
    return handle(self, item)
  end
end

-- The plugin's modules load only once it has started, and it can start more than once.
local extended = false

function M.setup()
  table.insert(require("leetcode.config").user.hooks.enter, function()
    if extended then
      return
    end
    extended = true
    for _, extend in ipairs { keep_testcases, shift_lines } do
      local ok, err = pcall(extend)
      if not ok then
        vim.notify("leetcode console not extended: " .. tostring(err), vim.log.levels.WARN)
      end
    end
  end)
end

return M
