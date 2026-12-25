-- Saves a solution whenever it is run or submitted, and whenever it is left: for the console,
-- the menu, another window or tab, or another program. leetcode.nvim deletes the buffer when its
-- window closes and its Exit button quits with :qa!, both without asking about unsaved text,
-- and /mock-algo reads and writes the file on disk. Text saved by mistake is one undo away,
-- as 'undofile' keeps the history.
--
-- These writes run no autocommands, so half-written code is not formatted; :w formats it.

local M = {}

local function save(buf)
  if not vim.bo[buf].modified then
    return
  end
  local ok, err = pcall(vim.api.nvim_buf_call, buf, function()
    vim.cmd "silent noautocmd update"
  end)
  if not ok then
    vim.notify("Solution not saved: " .. tostring(err), vim.log.levels.ERROR)
  end
end

function M.watch(question)
  vim.api.nvim_create_autocmd({ "BufLeave", "FocusLost" }, {
    group = vim.api.nvim_create_augroup("LeetcodeAutosave." .. question.bufnr, {}),
    buffer = question.bufnr,
    callback = function(ev)
      save(ev.buf)
    end,
  })

  -- The console opens without autocommands, so its opening and each run save on their own.
  for object, name in pairs { [question.console] = "show", [question] = "editor_submit_lines" } do
    local method = object[name]
    object[name] = function(...)
      save(question.bufnr)
      return method(...)
    end
  end
end

function M.setup()
  table.insert(require("leetcode.config").user.hooks.question_enter, M.watch)
end

return M
