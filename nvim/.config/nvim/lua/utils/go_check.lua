-- Go diagnostics for a whole module. A running gopls sends hints only for the files that are
-- open, so those of the others come from the gopls check command.

local M = {}

-- More files than this are not checked: gopls holds all their packages in memory at once.
M.max_files = 1500

local running ---@type vim.SystemObj?

function M.stop()
  if running then
    running:kill "sigterm"
    running = nil
  end
end

-- The Go files in buffers. The server reports on those itself, and knows their unsaved text,
-- which the command does not.
local function open_files()
  local files = {}
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].filetype == "go" then
      files[vim.fn.resolve(vim.api.nvim_buf_get_name(buf))] = true
    end
  end
  return files
end

---@param output string
local function parse(output)
  local open, items = open_files(), {}
  for line in vim.gsplit(output, "\n") do
    local file, row, col, text = line:match "^(/.-):(%d+):(%d+)%S*: (.*)$"
    if file and not open[vim.fn.resolve(file)] then
      items[#items + 1] = { filename = file, lnum = tonumber(row), col = tonumber(col), text = text, type = "N" }
    end
  end
  return items
end

-- Lists what gopls finds in the files of a module that are not open, without blocking. done gets quickfix items, or nil and a message. It is not called after M.stop.
---@param root string folder of the go.mod
---@param done fun(items: table[]?, message: string?)
function M.run(root, done)
  M.stop()
  local function start(command, on_success)
    local job
    job = vim.system(
      command,
      { cwd = root, text = true },
      vim.schedule_wrap(function(result)
        if running ~= job then
          return
        end
        running = nil
        if result.code ~= 0 then
          done(nil, command[1] .. ": " .. vim.trim(result.stderr))
        else
          on_success(result.stdout)
        end
      end)
    )
    running = job
  end

  -- go list leaves out files that this platform does not build, which gopls check refuses.
  local each = "{{range .%s}}{{$.Dir}}/{{.}}\n{{end}}"
  local format = each:format "GoFiles"
    .. each:format "CgoFiles"
    .. each:format "TestGoFiles"
    .. each:format "XTestGoFiles"
  start({ "go", "list", "-e", "-f", format, "./..." }, function(listed)
    local files = vim.split(listed, "\n", { trimempty = true })
    if #files == 0 then
      done {}
    elseif #files > M.max_files then
      done(nil, ("%d Go files are too many to check; only open files have hints"):format(#files))
    else
      start(vim.list_extend({ "gopls", "check", "-severity=hint" }, files), function(output)
        done(parse(output))
      end)
    end
  end)
end

return M
