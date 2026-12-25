-- The top of a Go solution file, which makes it a program of its own to gopls. It sits in the
-- "@leet imports" section, which the plugin folds and never submits, and holds:
--
-- * `//go:build ignore`, which gopls reads as "this file stands alone", so solutions in the
--   same folder can use the same names for their helpers;
-- * the package clause, which gopls requires;
-- * the types that LeetCode defines and shows only in a comment (TreeNode, ListNode, ...);
-- * a use of the solution function, which is otherwise reported as unused.
--
-- A file without this header gets it when it is opened, and keeps its own imports.
-- This reaches into plugin internals; setup is guarded so a plugin update that changes them
-- leaves the files as the plugin writes them.

local M = {}

--- The struct types a snippet defines in comments, as lines of code.
---@param code string
---@return string[]
local function commented_types(code)
  local out, inside = {}, false
  for line in vim.gsplit(code, "\n") do
    local text = line:match "^%s*%*%s?(.*)$" or line:match "^%s*//%s?(.*)$"
    if text and text:match "^type%s+%w+%s+struct%s*{" then
      out[#out + 1], inside = "", true
    end
    if text and inside then
      out[#out + 1] = (text:gsub("^    ", "\t"))
      inside = not text:match "}%s*$"
    end
  end
  return out
end

--- The lines of the imports section for a snippet.
---@param code string the snippet as LeetCode gives it
---@param imports? string[] import lines to keep
---@return string[]
function M.lines(code, imports)
  local lines = { "", "//go:build ignore", "", "package main" }
  if imports and #imports > 0 then
    vim.list_extend(lines, { "", unpack(imports) })
  end
  vim.list_extend(lines, commented_types(code))
  for name in ("\n" .. code):gmatch "\nfunc%s+(%l%w*)%(" do
    vim.list_extend(lines, { "", "var _ = " .. name })
  end
  lines[#lines + 1] = ""
  return lines
end

--- Gives a solution file opened in a buffer the header it lacks.
local function complete(question)
  local buf = question.bufnr
  local range = question:editor_section_range "imports"
  local section = range.complete and vim.list_slice(range.lines, range.start_i, range.end_i) or {}
  if vim.tbl_contains(section, "//go:build ignore") then
    return
  end
  local imports = vim.tbl_filter(function(line)
    return line ~= "" and not line:match "^package%s"
  end, section)
  local lines = M.lines(question:snippet(true), imports)
  if range.complete then
    vim.api.nvim_buf_set_lines(buf, range.start_i - 1, range.end_i, false, lines)
  else
    lines = vim.split(question:editor_section(lines, "imports") .. "\n", "\n")
    vim.api.nvim_buf_set_lines(buf, 0, 0, false, lines)
  end
  vim.api.nvim_buf_call(buf, function()
    vim.cmd "silent noautocmd update"
  end)
end

local function extend_question()
  local Question = require "leetcode-ui.question"
  local inject_imports = assert(Question.inject_imports)
  local open_buffer = assert(Question.open_buffer)

  function Question:inject_imports()
    if self.lang == "golang" then
      return M.lines(self:snippet(true))
    end
    return inject_imports(self)
  end

  function Question:open_buffer(existed)
    if existed and self.lang == "golang" then
      local ok, err = pcall(complete, self)
      if not ok then
        vim.notify("Go header not added: " .. tostring(err), vim.log.levels.WARN)
      end
    end
    return open_buffer(self, existed)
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
    local ok, err = pcall(extend_question)
    if not ok then
      vim.notify("leetcode Go header not set up: " .. tostring(err), vim.log.levels.WARN)
    end
  end)
end

return M
