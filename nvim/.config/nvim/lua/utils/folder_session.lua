-- One session per folder, written by itself when Neovim closes or opens another session, for
-- layouts that were never given a name. The dashboard and the project lists open them.
--
-- They stay out of the list of named sessions, and hold no terminals: opening a session runs
-- the commands of its terminals again, which nobody asked for here.

local leave = require "utils.session_leave"

local M = {}

local store = vim.fn.stdpath "state" .. "/folder_sessions"
local whole_folder, shown = false, false

local function session_name(folder)
  return vim.fs.basename(folder) .. "-" .. vim.fn.sha256(folder):sub(1, 12)
end

-- How many files are open, leaving out the messages git opens an editor for.
local function open_files()
  return #vim.tbl_filter(function(buf)
    return vim.bo[buf].buflisted
      and vim.bo[buf].buftype == ""
      and not vim.bo[buf].filetype:find "^git"
      and vim.fn.filereadable(vim.api.nvim_buf_get_name(buf)) == 1
  end, vim.api.nvim_list_bufs())
end

-- Writes the layout as the current folder's session. A Neovim opened for one file leaves the
-- folder's session alone, and so does one with a named session open, which has its own file.
function M.write()
  local files = open_files()
  if not shown or vim.v.this_session ~= "" or files == 0 or (files == 1 and not whole_folder) then
    return
  end
  local options = vim.o.sessionoptions
  vim.opt.sessionoptions:remove { "terminal", "blank" }
  MiniSessions.config.hooks.pre.write()
  local ok, err = pcall(function()
    vim.fn.mkdir(store, "p")
    vim.cmd.mksession { vim.fn.fnameescape(store .. "/" .. session_name(vim.fn.getcwd(-1, -1))), bang = true }
  end)
  vim.o.sessionoptions = options
  -- :mksession makes the file it wrote the open session, and mini.sessions would write it again.
  vim.v.this_session = ""
  if not ok then
    vim.notify("The layout was not saved: " .. tostring(err), vim.log.levels.WARN)
  end
end

-- Finds the newest session of folder: its name when it is a named one, else its own.
---@param folder string
---@return { name: string? }?
local function find(folder)
  require "mini.sessions" -- a key pressed as the dashboard appears comes before mini.nvim is loaded
  local own = vim.uv.fs_stat(store .. "/" .. session_name(folder))
  local newest, found = own and own.mtime.sec or -1, own and {} or nil
  for _, session in pairs(MiniSessions.detected) do
    if session.modify_time > newest and leave.folder_of(session.path) == folder then
      newest, found = session.modify_time, { name = session.name }
    end
  end
  return found
end

---@param folder string
---@param found { name: string? }
local function restore(folder, found)
  leave.ask(vim.fn.fnamemodify(folder, ":~"), function()
    if found.name then
      MiniSessions.read(found.name)
      return
    end
    vim.b.minisessions_config = { directory = store }
    local ok, err = pcall(MiniSessions.read, session_name(folder))
    vim.b.minisessions_config = nil
    if not ok then
      error(err, 0)
    end
    vim.v.this_session = ""
  end)
end

-- Opens the current folder's session.
function M.last()
  local folder = vim.fs.normalize(vim.fn.getcwd())
  local found = find(folder)
  if found then
    restore(folder, found)
  else
    local text = "No session for %s yet. One is saved when you quit."
    vim.notify(text:format(vim.fn.fnamemodify(folder, ":~")))
  end
end

-- Goes to folder: its session, or its files when it has none.
---@param folder string
function M.open(folder)
  folder = vim.fs.normalize(folder)
  local found = find(folder)
  if found then
    restore(folder, found)
  else
    vim.fn.chdir(folder)
    Snacks.picker.files()
  end
end

function M.setup()
  local arg = vim.fn.argv(0) --[[@as string]]
  whole_folder = arg == "" or vim.fn.isdirectory(arg) == 1
  if arg == "leetcode.nvim" then
    return
  end
  local group = vim.api.nvim_create_augroup("FolderSession", {})
  -- A closed terminal window takes its UI along before Neovim ends, so whether there was one
  -- is noted while it is there.
  shown = #vim.api.nvim_list_uis() > 0
  vim.api.nvim_create_autocmd("UIEnter", {
    group = group,
    callback = function()
      shown = true
    end,
  })
  vim.api.nvim_create_autocmd("VimLeavePre", { group = group, callback = M.write })
end

return M
