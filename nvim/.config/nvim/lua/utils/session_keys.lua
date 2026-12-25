-- The named sessions behind <leader>-: a list with folders, newest first, and questions where
-- something would be lost.

local M = {}

local function warn(text)
  vim.notify(text, vim.log.levels.WARN)
end

---@class NamedSession
---@field name string
---@field path string
---@field folder string?
---@field gone boolean the folder no longer exists
---@field open boolean
---@field time integer

-- The named sessions as they are on disk, newest first.
---@return NamedSession[]
local function list()
  require "mini.sessions" -- a key pressed as the dashboard appears comes before mini.nvim is loaded
  local found, dir = {}, vim.fs.normalize(MiniSessions.config.directory)
  for name, kind in vim.fs.dir(dir) do
    if kind == "file" then
      local path = dir .. "/" .. name
      local folder = require("utils.session_leave").folder_of(path)
      found[#found + 1] = {
        name = name,
        path = path,
        folder = folder,
        gone = folder ~= nil and vim.fn.isdirectory(folder) == 0,
        open = vim.fs.normalize(vim.v.this_session) == path,
        time = vim.fn.getftime(path),
      }
    end
  end
  table.sort(found, function(a, b)
    return a.time ~= b.time and a.time > b.time or a.time == b.time and a.name < b.name
  end)
  return found
end

local function row(session)
  local folder = session.folder and vim.fn.fnamemodify(session.folder, ":~") or ""
  return ("%s  %s%s%s"):format(session.name, folder, session.gone and " (gone)" or "", session.open and " (open)" or "")
end

---@param prompt string
---@param sessions NamedSession[]
---@param done fun(session: NamedSession)
local function choose(prompt, sessions, done)
  if #sessions == 0 then
    vim.notify "No other sessions are saved. <leader>-a saves this layout as one."
    return
  end
  vim.ui.select(sessions, { prompt = prompt, format_item = row }, function(session)
    if session then
      done(session)
    end
  end)
end

local function confirm(question, done)
  vim.ui.select({ "No", "Yes" }, { prompt = question }, function(answer)
    if answer == "Yes" then
      done()
    end
  end)
end

---@param session NamedSession
local function open(session)
  if session.gone then
    warn(("Not opened: %s is gone. <leader>-d deletes the session."):format(vim.fn.fnamemodify(session.folder, ":~")))
    return
  end
  require("utils.session_leave").ask(session.name, function()
    MiniSessions.read(session.name)
  end)
end

local function others()
  return vim.tbl_filter(function(session)
    return not session.open
  end, list())
end

function M.select()
  choose("Open a session", others(), open)
end

-- Opens the newest session that is not open: the one before this, after a switch.
function M.latest()
  local sessions = others()
  if #sessions == 0 then
    choose("", sessions, open)
  else
    open(sessions[1])
  end
end

function M.add()
  local name = vim.trim(vim.fn.input "Session Name > "):gsub("[/\\]", "-")
  if name == "" then
    return
  end
  if vim.uv.fs_stat(vim.fs.normalize(MiniSessions.config.directory) .. "/" .. name) then
    confirm(("Session '%s' already exists. Replace it with this layout?"):format(name), function()
      MiniSessions.write(name)
    end)
  else
    MiniSessions.write(name)
  end
end

-- Writes the open session, or asks which one this layout replaces.
function M.update()
  for _, session in ipairs(list()) do
    if session.open then
      MiniSessions.write(session.name)
      return
    end
  end
  choose("Replace a session with this layout", list(), function(session)
    confirm(("Replace '%s' with this layout?"):format(session.name), function()
      MiniSessions.write(session.name)
    end)
  end)
end

-- Moves a session to the Trash. The open one is closed as a session; its files stay open.
function M.delete()
  choose("Move a session to the Trash", list(), function(session)
    require("utils.trash").put(session.path, function(err)
      if err then
        warn(("Could not trash '%s': %s"):format(session.name, err))
        return
      end
      if session.open then
        vim.v.this_session = ""
      end
      vim.notify(("Moved to the Trash: session '%s'"):format(session.name))
    end)
  end)
end

return M
