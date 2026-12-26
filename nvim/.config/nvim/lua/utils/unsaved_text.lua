-- Finds the text that a Neovim which was killed left in its swap file, when the file is opened
-- again, and offers it: to compare, to put back, or to throw away.
--
-- Neovim itself asks only about the first swap file, .swp. A second Neovim with the same file
-- open writes .swo, a third .swn, and the text in those would never be mentioned. It also takes
-- any program that has the dead Neovim's process number for a Neovim that still runs.

local M = {}

local seen = {} ---@type table<string, boolean>
local queue, asking = {}, false
local restored = {} ---@type table<integer, string> the swap file whose text was put in a buffer

local function warn(text)
  vim.notify(text, vim.log.levels.WARN)
end

-- Whether the process is a Neovim. When that cannot be told, it is taken for one.
local function runs(pid)
  if pid <= 0 then
    return false
  end
  local ok, process = pcall(vim.api.nvim_get_proc, pid)
  return not ok or process ~= nil and (process.name or ""):find "nvim" ~= nil
end

---@param path string
---@param name string the file being edited
local function is_left_behind(path, name)
  local info = vim.fn.swapinfo(path)
  if info.error or info.dirty == 0 or runs(info.pid) then
    return false
  end
  -- The home folder is stored as ~user, and a long name is cut, so two files can share a stem.
  return vim.endswith(name, (info.fname:gsub("^~[^/]*", "")))
end

-- The swap files with unsaved text for the file in buf, whose Neovim no longer runs.
---@param buf integer
---@return string[]
function M.find(buf)
  local own, name = vim.fn.swapname(buf), vim.uv.fs_realpath(vim.api.nvim_buf_get_name(buf))
  name = name or vim.api.nvim_buf_get_name(buf)
  local dir, stem = vim.fs.dirname(own), vim.fs.basename(own):gsub("%.%w+$", "")
  local found = {}
  for file in vim.fs.dir(dir) do
    local path = dir .. "/" .. file
    if vim.startswith(file, stem .. ".s") and #file == #stem + 4 and path ~= own and is_left_behind(path, name) then
      found[#found + 1] = path
    end
  end
  return found
end

-- Whether the text is over a month old and the file has changed since. The date of the file
-- alone does not tell, because a git pull sets it too.
local function is_outdated(path, name)
  local left = vim.fn.getftime(path)
  return vim.fn.getftime(name) > left and os.time() - left > 30 * 24 * 60 * 60
end

-- Reads the text of a swap file in a Neovim of its own, since :recover takes over a buffer.
---@param path string
---@param done fun(lines: string[]?)
function M.read(path, done)
  local out = vim.fn.tempname()
  local command = { vim.v.progpath, "--clean", "-n", "-i", "NONE", "--headless" }
  vim.list_extend(command, { "-c", "silent! noautocmd recover! " .. vim.fn.fnameescape(path) })
  vim.list_extend(command, { "-c", "silent! noautocmd write! " .. vim.fn.fnameescape(out), "-c", "qa!" })
  vim.system(command, { timeout = 20000 }, function()
    vim.schedule(function()
      local ok, lines = pcall(vim.fn.readfile, out)
      vim.fn.delete(out)
      done(ok and table.concat(lines) ~= "" and lines or nil)
    end)
  end)
end

local function throw_away(path)
  require("utils.trash").put(path, function(err)
    if err then
      warn("The recovery file is still there: " .. err)
    end
  end)
end

local function compare(buf, lines)
  vim.cmd "diffthis"
  vim.cmd "rightbelow vnew"
  vim.bo.buftype, vim.bo.bufhidden = "nofile", "wipe"
  vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
  vim.bo.filetype = vim.bo[buf].filetype
  vim.wo.winbar = "Unsaved text: do in the file takes a change from here"
  vim.cmd "diffthis"
end

local function put_back(buf, lines, path)
  local ok, err = pcall(vim.api.nvim_buf_set_lines, buf, 0, -1, false, lines)
  if not ok then
    warn("Not put back: " .. tostring(err))
    return
  end
  restored[buf] = path
  vim.notify "The unsaved text is back. Save to keep it, or undo."
  vim.api.nvim_create_autocmd("BufWritePost", {
    buffer = buf,
    once = true,
    callback = function()
      -- Text put in after this one took its place, so this one is still only in its swap file.
      if restored[buf] == path then
        restored[buf] = nil
        throw_away(path)
      end
    end,
  })
end

local function next_question()
  local ask = not asking and table.remove(queue, 1)
  if ask then
    asking = true
    ask(function()
      asking = false
      vim.schedule(next_question)
    end)
  end
end

---@param buf integer
---@param path string
---@param lines string[]
---@param batch { put_off: boolean? } shared by the texts found together for the file
---@param done fun()
local function ask(buf, path, lines, batch, done)
  if batch.put_off then
    done()
    return
  end
  local win = vim.fn.bufwinid(buf)
  if win == -1 then
    seen[path] = nil -- asked when the file is shown again
    done()
    return
  end
  local name = vim.api.nvim_buf_get_name(buf)
  local left = vim.fn.getftime(path)
  local since = vim.fn.getftime(name) > left and ", older than the file" or ""
  local prompt = ("%s has unsaved text from %s%s"):format(vim.fs.basename(name), os.date("%b %d %Y %H:%M", left), since)
  local choices = {
    { "Compare it with the file", compare },
    { "Put it in the file", put_back },
    {
      "Move it to the Trash",
      function()
        throw_away(path)
      end,
    },
    {
      "Not now",
      function()
        batch.put_off = true
      end,
    },
  }
  vim.ui.select(choices, {
    prompt = prompt,
    format_item = function(choice)
      return choice[1]
    end,
  }, function(choice)
    if choice and vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_buf(win) == buf then
      vim.api.nvim_win_call(win, function()
        choice[2](buf, lines, path)
      end)
    elseif not choice then
      batch.put_off = true
    end
    done()
  end)
end

-- Offers what other Neovims left for the file in buf. Text that is in the file already needs
-- no question. "Not now", or closing the question, puts off the file's other texts as well.
-- Outdated text stays in its swap file, and is not asked about.
---@param buf integer
function M.check(buf)
  if not vim.api.nvim_buf_is_loaded(buf) or vim.bo[buf].buftype ~= "" or not vim.bo[buf].swapfile then
    return
  end
  if vim.fn.swapname(buf) == "" then
    if not seen[""] and vim.api.nvim_buf_get_name(buf) ~= "" then
      seen[""] = true
      warn("Unsaved text is lost if Neovim dies: no recovery file can be made in " .. vim.o.directory)
    end
    return
  end
  local batch = {}
  for _, path in ipairs(M.find(buf)) do
    if not seen[path] and not is_outdated(path, vim.api.nvim_buf_get_name(buf)) then
      seen[path] = true
      M.read(path, function(lines)
        if not lines then
          warn(("Unsaved text could not be read from %s. Try: nvim -r"):format(path))
        elseif not vim.api.nvim_buf_is_loaded(buf) then
          seen[path] = nil
        elseif vim.deep_equal(lines, vim.api.nvim_buf_get_lines(buf, 0, -1, false)) then
          throw_away(path)
        else
          queue[#queue + 1] = function(done)
            ask(buf, path, lines, batch, done)
          end
          next_question()
        end
      end)
    end
  end
end

-- Makes the swap file again when something deleted it while the file is open.
---@param buf integer
function M.keep_swap_file(buf)
  local path = vim.bo[buf].swapfile and vim.fn.swapname(buf) or ""
  if path ~= "" and not vim.uv.fs_stat(path) then
    vim.bo[buf].swapfile = false
    vim.bo[buf].swapfile = true
  end
end

function M.setup()
  local group = vim.api.nvim_create_augroup("UnsavedText", {})
  -- Opens the file without Neovim's own question, which check() asks in its place. Without a
  -- screen nobody would see that one, so Neovim's stays.
  vim.api.nvim_create_autocmd("SwapExists", {
    group = group,
    callback = function()
      local info = vim.fn.swapinfo(vim.v.swapname)
      if not info.error and not runs(info.pid) and #vim.api.nvim_list_uis() > 0 then
        vim.v.swapchoice = "e"
      end
    end,
  })
  vim.api.nvim_create_autocmd({ "CursorHold", "CursorHoldI", "FocusLost" }, {
    group = group,
    callback = function(ev)
      M.keep_swap_file(ev.buf)
    end,
  })
  vim.api.nvim_create_autocmd({ "BufReadPost", "BufNewFile", "BufWinEnter" }, {
    group = group,
    callback = function(ev)
      if #vim.api.nvim_list_uis() > 0 then
        vim.schedule(function()
          M.check(ev.buf)
        end)
      end
    end,
  })
end

return M
