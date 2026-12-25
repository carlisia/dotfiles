-- Session files, shared by the named sessions and the folder sessions: reading what one holds,
-- and writing one so that a failure leaves the file that was there.

local M = {}

-- When this Neovim took up the layout it has: its start, or the last session it opened.
M.since = 0

-- Notes that a layout is taken up now.
function M.begin()
  local sec, usec = vim.uv.gettimeofday()
  M.since = sec + usec / 1e6
end
M.begin()

local ending = '" vim: set ft=vim :'
local seen = {} ---@type table<string, string>

---@class SessionFile
---@field name string
---@field path string
---@field folder string? the folder it moves to
---@field files string[] in order of name
---@field whole boolean false for a file that was cut off, or is no session
---@field time number when it was written
---@field named boolean? false or nil for one saved by itself
---@field since number when the Neovim that wrote it took up the layout; time if not known

---@param path string
---@return SessionFile?
function M.read(path)
  local stat = vim.uv.fs_stat(path)
  if not stat or stat.type ~= "file" then
    return
  end
  local time = stat.mtime.sec + stat.mtime.nsec / 1e9
  local session = { name = vim.fs.basename(path), path = path, files = {}, whole = false, time = time, since = time }
  local ok, lines = pcall(vim.fn.readfile, path)
  for _, line in ipairs(ok and lines or {}) do
    local folder, file = line:match "^cd (.+)$", line:match "^badd %+%d+ (.+)$"
    if folder and not session.folder then
      session.folder = vim.fs.normalize((folder:gsub("\\(.)", "%1")))
    elseif file then
      session.files[#session.files + 1] = file
    end
    session.whole = session.whole or line == ending
    session.since = tonumber(line:match '^" since ([%d.]+)$') or session.since
  end
  table.sort(session.files)
  return session
end

-- The sessions in dir, newest first. Files still being written have a dot in front.
---@param dir string
---@return SessionFile[]
function M.list(dir)
  local found = {}
  for name in vim.fs.dir(dir) do
    found[#found + 1] = name:sub(1, 1) ~= "." and M.read(dir .. "/" .. name) or nil
  end
  table.sort(found, function(a, b)
    return a.time ~= b.time and a.time > b.time or a.time == b.time and a.name < b.name
  end)
  return found
end

local function stamp(path)
  local stat = vim.uv.fs_stat(path)
  return stat and ("%d.%d %d"):format(stat.mtime.sec, stat.mtime.nsec, stat.size) or "none"
end

-- Notes the file as this Neovim knows it, for changed().
---@param path string
function M.know(path)
  seen[path] = stamp(path)
end

-- Whether another Neovim wrote or deleted the file since this one read or wrote it.
---@param path string
function M.changed(path)
  if seen[path] then
    return seen[path] ~= stamp(path)
  end
  local stat = vim.uv.fs_stat(path)
  return not stat or stat.mtime.sec + stat.mtime.nsec / 1e9 > M.since
end

-- Writes the layout to path, through a file beside it that takes its place once it is whole.
-- v:this_session stays as it was.
---@param path string
---@return string? err
function M.write(path)
  local open = vim.v.this_session
  local part = ("%s/.%s.%d"):format(vim.fs.dirname(path), vim.fs.basename(path), vim.uv.os_getpid())
  local ok, err = pcall(function()
    MiniSessions.config.hooks.pre.write()
    pcall(vim.fn.mkdir, vim.fs.dirname(path), "p") -- fails when another Neovim makes it at this moment
    vim.cmd.mksession { vim.fn.fnameescape(part), bang = true }
    assert(vim.fn.writefile({ ('" since %.6f'):format(M.since) }, part, "a") == 0, "the file could not be written")
    local written = M.read(part)
    assert(
      written and written.whole and math.abs(written.since - M.since) < 1e-3,
      "the file was cut off; is the disk full?"
    )
    assert(vim.uv.fs_rename(part, path))
  end)
  vim.v.this_session = open
  if not ok then
    vim.uv.fs_unlink(part)
    return (tostring(err):gsub("^.-(E%d+:)", "%1"))
  end
  M.know(path)
end

-- Says that a layout was not saved. While Neovim closes, a notification would vanish with it,
-- so it waits for a key, if there is someone to press it.
---@param err string
function M.failed(err)
  local text = "The layout was not saved: " .. err
  if vim.v.exiting == vim.NIL then
    vim.notify(text, vim.log.levels.WARN)
  elseif vim.v.dying == 0 and #vim.api.nvim_list_uis() > 0 then
    pcall(vim.cmd, "Noice disable") -- its windows are not drawn any more by now
    vim.fn.confirm(text, "&OK", 1, "Warning")
  end
end

return M
