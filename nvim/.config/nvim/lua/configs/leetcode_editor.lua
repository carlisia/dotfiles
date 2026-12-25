-- Where the cursor starts in a leetcode.nvim solution, and how comments continue there.
--
-- * An opened solution puts the cursor where it was last, or on the first line of the
--   function body in a file that is new.
-- * Below "@leet end" is the scratch area, all comments: there, o, O and Enter start the new
--   line with the comment leader, and a "//" typed after it replaces it instead of doubling
--   it. In the code above they follow 'formatoptions'.

local M = {}

-- file name -> cursor, for a problem closed and opened again in one session
local left = {}

local function place_cursor(question)
  local buf, win = question.bufnr, question.winid
  local last = vim.api.nvim_buf_line_count(buf)
  local pos = left[vim.api.nvim_buf_get_name(buf)] or vim.api.nvim_buf_get_mark(buf, '"')
  if pos[1] <= 1 or pos[1] > last then
    local range = question:editor_section_range "code"
    if not range.complete then
      return
    end
    pos = { range.start_i, 0 }
    for i = range.start_i + 1, range.end_i do
      if range.lines[i]:match "^%s*$" and range.lines[i - 1]:match "[{:]%s*$" then
        pos = { i, #range.lines[i] }
        break
      end
    end
  end
  vim.api.nvim_win_set_cursor(win, pos)
  vim.api.nvim_win_call(win, function()
    vim.cmd "normal! zv"
  end)
end

-- Types a slash. As the second one right after a comment leader, it replaces the leader.
local function slash()
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  local line = vim.api.nvim_get_current_line()
  if vim.bo.formatoptions:find "r" and line:sub(1, col):match "^%s*//%s+/$" then
    local indent = #line:match "^%s*"
    vim.api.nvim_buf_set_text(0, row - 1, indent, row - 1, col, { "//" })
    vim.api.nvim_win_set_cursor(0, { row, indent + 2 })
  else
    vim.api.nvim_feedkeys("/", "ni", false)
  end
end

local function watch(question)
  local buf = question.bufnr
  local code_options = vim.bo[buf].formatoptions
  vim.keymap.set("i", "/", slash, { buffer = buf, desc = "Slash, or restart the comment" })
  local group = vim.api.nvim_create_augroup("LeetcodeEditor." .. buf, {})
  vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI" }, {
    group = group,
    buffer = buf,
    callback = function()
      local scratch = vim.fn.search("@leet end", "bnW") > 0
      vim.bo[buf].formatoptions = code_options .. (scratch and "ro" or "")
    end,
  })
  vim.api.nvim_create_autocmd("BufLeave", {
    group = group,
    buffer = buf,
    callback = function()
      left[vim.api.nvim_buf_get_name(buf)] = vim.api.nvim_win_get_cursor(0)
    end,
  })
end

function M.setup()
  vim.list_extend(require("leetcode.config").user.hooks.question_enter, { place_cursor, watch })
end

return M
