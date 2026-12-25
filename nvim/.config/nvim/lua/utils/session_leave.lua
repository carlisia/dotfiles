-- What the named sessions and the folder sessions share: where a session goes, and the
-- question before one takes the place of the open files.

local M = {}

-- The folder a session file moves to, or nil.
---@param path string
---@return string?
function M.folder_of(path)
  local ok, lines = pcall(vim.fn.readfile, path, "", 40)
  for _, line in ipairs(ok and lines or {}) do
    local folder = line:match "^cd (.+)$"
    if folder then
      return vim.fs.normalize((folder:gsub("\\(.)", "%1")))
    end
  end
end

local function unsaved()
  return vim.tbl_filter(function(buf)
    return vim.bo[buf].modified and vim.bo[buf].buflisted
  end, vim.api.nvim_list_bufs())
end

-- The commands running in terminals. A shell that waits for one is not running anything, and
-- the dashboard's own terminals only draw its pictures.
local function running()
  local commands = {}
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    local own = vim.bo[buf].filetype == "snacks_dashboard"
    local job = vim.bo[buf].buftype == "terminal" and not own and vim.b[buf].terminal_job_id
    local ok, pid = pcall(vim.fn.jobpid, job or 0)
    if ok then
      local command = vim.api.nvim_buf_get_name(buf):match "^term://.-//%d+:(.*)$" or ""
      local shell = vim.fs.basename(vim.split(command, " ")[1]) == vim.fs.basename(vim.split(vim.o.shell, " ")[1])
      if not shell or #vim.api.nvim_get_proc_children(pid) > 0 then
        commands[#commands + 1] = command
      end
    end
  end
  return commands
end

-- Runs go, which opens target. It closes every buffer, so unsaved text and running commands
-- are named first; a yes saves the text, and go runs only once all of it is saved.
---@param target string
---@param go fun()
function M.ask(target, go)
  local text, commands, reasons = unsaved(), running(), {}
  if #text > 0 then
    local names = vim.tbl_map(function(buf)
      local name = vim.api.nvim_buf_get_name(buf)
      return name == "" and "a file with no name" or vim.fs.basename(name)
    end, text)
    reasons[1] = "Save " .. table.concat(names, ", ")
  end
  if #commands > 0 then
    reasons[#reasons + 1] = "Stop " .. table.concat(commands, ", ")
  end
  if #reasons == 0 then
    go()
    return
  end
  local question = ("%s, and open %s?"):format(table.concat(reasons, ". "), target)
  vim.ui.select({ "No", "Yes" }, { prompt = question }, function(answer)
    if answer ~= "Yes" then
      return
    end
    for _, buf in ipairs(text) do
      local ok, err = pcall(vim.api.nvim_buf_call, buf, function()
        vim.cmd "silent write"
      end)
      if not ok then
        vim.notify("Not opened. " .. tostring(err):gsub("^.-(E%d+:)", "%1"), vim.log.levels.WARN)
        return
      end
    end
    go()
  end)
end

return M
