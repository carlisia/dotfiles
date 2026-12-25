-- Who wrote the current line. Both functions ask git about the text in the buffer, so a line
-- keeps its commits when edits above it, saved or not, have moved it.

local M = {}

--- Shows the commit that wrote the line, in a popup that q closes.
function M.blame()
  if not require("gitsigns.cache").cache[vim.api.nvim_get_current_buf()] then
    vim.notify "Git has no commits of this file"
    return
  end
  require("gitsigns").blame_line({ full = true }, function()
    vim.schedule(function()
      require("gitsigns.popup").focus_open "blame"
    end)
  end)
end

--- Lists the commits that changed the line.
function M.log()
  local file, lnum = vim.uv.fs_realpath(vim.api.nvim_buf_get_name(0)), vim.api.nvim_win_get_cursor(0)[1]
  local cwd = file and vim.fs.root(file, ".git")
  if not cwd then
    vim.notify "Git has no commits of this file"
    return
  end
  local text = table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n") .. "\n"
  local cmd = { "git", "blame", "--porcelain", "--contents", "-", "-L", lnum .. ",+1", "--", file }
  local res = vim.system(cmd, { cwd = cwd, stdin = text, text = true }):wait()
  local commit, line = res.stdout:match "^(%x+) (%d+)"
  if res.code ~= 0 or not commit then
    vim.notify "Git has no commits of this file"
  elseif commit:match "^0+$" then
    vim.notify(("Line %d is not committed yet"):format(lnum))
  else
    -- The line's number and the file's name are the ones in the commit that wrote it.
    local range = ("-L%s,+1:%s"):format(line, res.stdout:match "\nfilename ([^\n]+)")
    Snacks.picker.git_log_file {
      title = "Git Log Line",
      follow = false,
      finder = function(opts, ctx)
        opts.current_file = false
        opts.cmd_args = { commit, range }
        local find = require("snacks.picker.source.git").log(opts, ctx)
        return function(cb)
          find(function(item)
            item.cwd, item.file, item.files = cwd, file, { file }
            cb(item)
          end)
        end
      end,
    }
  end
end

return M
