-- Sessions that are saved by themselves when Neovim closes or opens another session, for
-- layouts that were never given a name. The dashboard and the project lists open them.
--
-- A folder has one file per layout, since two Neovims can be open in it: each writes a file of
-- its own, and removes the one it opened and any with the same files. They hold no terminals:
-- opening a session runs the commands of its terminals again, which nobody asked for here.

local file = require "utils.session_file"
local leave = require "utils.session_leave"

local M = {}

local store = vim.fn.stdpath "state" .. "/folder_sessions"
local kept = 10 -- layouts of a folder
local whole_folder, shown = false, false
local opened ---@type string? the file of the layout this Neovim opened

local function real(folder)
  return vim.uv.fs_realpath(folder) or vim.fs.normalize(folder)
end

local function prefix(folder)
  return vim.fn.strcharpart(vim.fs.basename(folder), 0, 40) .. "-" .. vim.fn.sha256(folder):sub(1, 12)
end

-- The layouts of folder, newest first.
---@param folder string
---@return SessionFile[]
function M.layouts(folder)
  local start = prefix(real(folder))
  return vim.tbl_filter(function(session)
    return vim.startswith(session.name, start)
  end, file.list(store))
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

-- Saves the layout for the current folder. The file at keep stays, whatever it holds.
---@param keep string?
local function save(keep)
  local folder = real(vim.fn.getcwd(-1, -1))
  local path = ("%s/%s-%d-%d"):format(store, prefix(folder), file.since, vim.uv.os_getpid())
  local options = vim.o.sessionoptions
  vim.opt.sessionoptions:remove { "terminal", "blank" }
  local err = file.write(path)
  vim.o.sessionoptions = options
  if err then
    file.failed(err)
    return
  end
  local layouts = M.layouts(folder)
  local files = assert(file.read(path)).files
  for i, layout in ipairs(layouts) do
    local mine = layout.path == opened or vim.deep_equal(layout.files, files)
    if layout.path ~= path and layout.path ~= keep and (mine or i > kept) then
      vim.uv.fs_unlink(layout.path)
    end
  end
  opened = path
end

-- Saves the layout unless a named session is open, which has its own file. A Neovim opened for
-- one file leaves the folder's layouts alone.
---@param keep string? a session file about to be opened
function M.write(keep)
  local files = open_files()
  if shown and vim.v.this_session == "" and files > 0 and (files > 1 or whole_folder) then
    save(keep)
  end
end

-- Takes the place of MiniSessions.write, which also saves the open session when Neovim closes
-- or opens another one. When another Neovim has saved or deleted that session since, its file
-- stays as it is, and the layout is saved for the folder instead.
---@param name string?
---@param opts { verbose: boolean? }?
function M.write_named(name, opts)
  opts = opts or {}
  local dir = vim.fs.normalize(MiniSessions.config.directory)
  local path = name and dir .. "/" .. name or vim.fs.normalize(vim.v.this_session)
  assert(path ~= "", "No session is open")
  local title = vim.fs.basename(path)
  -- Outside dir is the temporary file that :restart brings the layout back from.
  if not name and vim.fs.dirname(path) == dir and file.changed(path) then
    if open_files() > 0 then
      save()
      vim.notify(("Another Neovim changed session '%s', so this layout was saved without a name."):format(title))
    end
    return
  end
  local err = file.write(path)
  if err then
    file.failed(err)
    return
  end
  vim.v.this_session = path
  if opts.verbose ~= false then
    vim.notify(("Saved session '%s'"):format(title))
  end
end

-- Notes that the session at path has been opened.
---@param path string
function M.opened(path)
  file.begin()
  file.know(path)
  opened = path
end

-- The sessions to open for folder: the newest, and those of Neovims that were open beside it.
---@param folder string
---@return SessionFile[]
local function find(folder)
  require "mini.sessions" -- a key pressed as the dashboard appears comes before mini.nvim is loaded
  local all = M.layouts(folder)
  for _, session in ipairs(file.list(vim.fs.normalize(MiniSessions.config.directory))) do
    if session.folder and real(session.folder) == real(folder) then
      session.named = true
      all[#all + 1] = session
    end
  end
  table.sort(all, function(a, b)
    return a.time > b.time
  end)
  local found, damaged = {}, false
  for _, session in ipairs(all) do
    if not session.whole then
      damaged = damaged or #found == 0
    elseif #found == 0 or session.time > found[1].since then
      found[#found + 1] = session
    end
  end
  if damaged then
    vim.notify("The newest session of this folder is damaged and was left out.", vim.log.levels.WARN)
  end
  return found
end

-- What a list shows for a session: its name, or its files.
---@param session SessionFile
function M.title(session)
  if session.named then
    return session.name
  end
  local names = vim.tbl_map(vim.fs.basename, vim.list_slice(session.files, 1, 4))
  local more = #session.files - #names
  return table.concat(names, ", ") .. (more > 0 and (" and %d more"):format(more) or "")
end

---@param session SessionFile
---@param target string what the question about unsaved text calls it
function M.restore(session, target)
  leave.ask(target, function()
    if session.named then
      MiniSessions.read(session.name)
      return
    end
    vim.b.minisessions_config = { directory = store }
    local ok, err = pcall(MiniSessions.read, session.name)
    vim.b.minisessions_config = nil
    if not ok then
      error(err, 0)
    end
    vim.v.this_session = ""
  end)
end

---@param folder string
---@param found SessionFile[]
local function choose(folder, found)
  local target = vim.fn.fnamemodify(folder, ":~")
  if #found == 1 then
    M.restore(found[1], target)
    return
  end
  local prompt = ("%s was open in %d Neovims. Open which layout?"):format(target, #found)
  local function row(session)
    return M.title(session) .. os.date("  (%H:%M)", math.floor(session.time))
  end
  vim.ui.select(found, { prompt = prompt, format_item = row }, function(session)
    if session then
      M.restore(session, target)
    end
  end)
end

-- Opens the current folder's session.
function M.last()
  local folder = vim.fs.normalize(vim.fn.getcwd())
  local found = find(folder)
  if #found > 0 then
    choose(folder, found)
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
  if #found > 0 then
    choose(folder, found)
  else
    vim.fn.chdir(folder)
    Snacks.picker.files()
  end
end

function M.setup()
  MiniSessions.write = M.write_named -- luacheck: ignore 122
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
  vim.api.nvim_create_autocmd("VimLeavePre", {
    group = group,
    callback = function()
      M.write()
    end,
  })
end

return M
