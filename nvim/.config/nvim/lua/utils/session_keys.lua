-- The named sessions behind <leader>-: a list with folders, newest first, and questions where
-- something would be lost.

local folders = require "utils.folder_session"
local file = require "utils.session_file"

local M = {}

local function warn(text)
  vim.notify(text, vim.log.levels.WARN)
end

---@class NamedSession: SessionFile
---@field gone boolean the folder no longer exists
---@field open boolean

-- The named sessions as they are on disk, newest first.
---@return NamedSession[]
local function list()
  require "mini.sessions" -- a key pressed as the dashboard appears comes before mini.nvim is loaded
  local found = file.list(vim.fs.normalize(MiniSessions.config.directory))
  for _, session in ipairs(found) do
    session.named = true
    session.gone = session.folder ~= nil and vim.fn.isdirectory(session.folder) == 0
    session.open = vim.fs.normalize(vim.v.this_session) == session.path
  end
  return found
end

local function row(session)
  local folder = session.folder and vim.fn.fnamemodify(session.folder, ":~") or ""
  local state = not session.whole and " (damaged)" or session.gone and " (gone)" or session.open and " (open)" or ""
  return ("%s  %s%s"):format(folders.title(session), folder, state)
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
  if not session.whole then
    warn(("Not opened: session '%s' is damaged. <leader>-d deletes it."):format(session.name))
    return
  end
  if session.gone then
    warn(("Not opened: %s is gone. <leader>-d deletes the session."):format(vim.fn.fnamemodify(session.folder, ":~")))
    return
  end
  folders.restore(session, folders.title(session))
end

local function others()
  return vim.tbl_filter(function(session)
    return not session.open
  end, list())
end

-- Lists the named sessions, then the layouts of this folder that were saved by themselves.
function M.select()
  local sessions = others()
  for _, layout in ipairs(folders.layouts(vim.fn.getcwd())) do
    sessions[#sessions + 1] = layout.whole and layout or nil
  end
  choose("Open a session", sessions, open)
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
    if session.open and file.changed(session.path) then
      confirm(("Another Neovim saved '%s' since. Replace it with this layout?"):format(session.name), function()
        MiniSessions.write(session.name)
      end)
      return
    elseif session.open then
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
