-- Adapted from: https://github.com/desdic/neovim/blob/e22e397238bc8a53e2bbff885992756e99067014/lua/core/format.lua
local toggle_states = {
  autocomplete = {
    [true] = "🔠 ",
    [false] = "⛔ ",
  },
  format_on_save = {
    [true] = "✨ ",
    [false] = "🔕 ",
  },
  inlay_hints = {
    [true] = "🔍  ",
    [false] = "❌ ",
  },
}

local M = {
  -- Filetypes marked to be excluded from autoformat on save (by the toggling)
  excluded_filetypes = {},
}

function M.autoformat_on_save()
  local filetype = vim.o.filetype
  local is_excluded = M.excluded_filetypes[filetype]
  M.excluded_filetypes[filetype] = not is_excluded
  local state = M.excluded_filetypes[filetype] and "disabled" or "enabled"
  vim.notify("AutoFormat on save for " .. filetype .. " " .. state)
end

--- Check if format-on-save is enabled for current filetype
local function is_format_on_save_enabled()
  local filetype = vim.o.filetype
  return not M.excluded_filetypes[filetype]
end

--- Fetch emoji representing current format-on-save state
function M.autoformat_on_save_emoji()
  return toggle_states.format_on_save[is_format_on_save_enabled()]
end

M.loclist = function()
  vim.schedule(function()
    local is_open = false
    for _, win in ipairs(vim.fn.getwininfo()) do
      if win.loclist == 1 then
        is_open = true
        break
      end
    end

    if is_open then
      vim.cmd "lclose"
    else
      -- Populate loclist from diagnostics
      vim.diagnostic.setloclist { open = false } -- don't open yet

      -- Check if we have items
      local loclist = vim.fn.getloclist(0)
      if not vim.tbl_isempty(loclist) then
        vim.cmd "lopen"
      else
        vim.notify("No buffer diagnostics", vim.log.levels.WARN)
      end
    end
  end)
end

local function quickfix_is_open()
  return vim.fn.getqflist({ winid = 0 }).winid ~= 0
end

-- Adds to the quickfix list what the Go server leaves out: the hints of the files that are
-- not open. An empty list opens once there are any.
local function add_go_hints(root)
  local id, from = vim.fn.getqflist({ id = 0 }).id, vim.api.nvim_get_current_win()
  local was_open = quickfix_is_open()
  require("utils.go_check").run(root, function(found, message)
    if not found then
      vim.notify(message or "", vim.log.levels.WARN)
      return
    end
    -- The server already lists the compile errors of every package.
    local listed = {}
    for _, item in ipairs(vim.fn.getqflist({ id = id, items = 0 }).items or {}) do
      listed[vim.fn.resolve(vim.api.nvim_buf_get_name(item.bufnr)) .. ":" .. item.lnum .. ":" .. item.col] = true
    end
    found = vim.tbl_filter(function(item)
      return not listed[vim.fn.resolve(item.filename) .. ":" .. item.lnum .. ":" .. item.col]
    end, found)
    if #found > 0 then
      vim.fn.setqflist({}, "a", { id = id, items = found })
    end
    if was_open then
      return
    elseif #found == 0 then
      vim.notify("No workspace diagnostics", vim.log.levels.WARN)
    elseif vim.api.nvim_get_current_win() == from and vim.api.nvim_get_mode().mode == "n" then
      vim.cmd "copen"
    else
      vim.notify(#found .. " workspace diagnostics are in the quickfix list")
    end
  end)
end

M.quickfix = function()
  vim.schedule(function()
    if quickfix_is_open() then
      require("utils.go_check").stop()
      vim.cmd "cclose"
      return
    end

    -- Reopen a list something else made, such as a search; otherwise list the diagnostics.
    local list = vim.fn.getqflist { size = 0, title = 0 }
    local root
    if list.size == 0 or list.title == "Diagnostics" then
      root = vim.fs.root(0, "go.mod")
      vim.diagnostic.setqflist { open = false } -- don't open yet
    end

    if not vim.tbl_isempty(vim.fn.getqflist()) then
      vim.cmd "copen"
    elseif not root then
      vim.notify("No workspace diagnostics", vim.log.levels.WARN)
    end
    if root then
      add_go_hints(root)
    end
  end)
end

-- Manually enable/disable
vim.g.cmptoggle = true
M.autocomplete = function()
  vim.g.cmptoggle = not vim.g.cmptoggle

  require("cmp").setup {
    enabled = function()
      return vim.g.cmptoggle
    end,
  }
  local status = vim.g.cmptoggle and "enabled" or "disabled"
  vim.notify("AutoComplete " .. status, vim.log.levels.INFO)
end

function M.completion_emoji()
  return toggle_states.autocomplete[vim.g.cmptoggle]
end

--- Fetch emoji representing current state
function M.inlay_emoji()
  local bufnr = vim.api.nvim_get_current_buf()

  -- Ensure the buffer is valid
  if not vim.api.nvim_buf_is_valid(bufnr) then
    print "❌ Invalid buffer"
    return toggle_states.inlay_hints[false]
  end

  -- Ensure `is_enabled` function exists
  if not vim.lsp.inlay_hint or not vim.lsp.inlay_hint.is_enabled then
    print "❌ Inlay hints feature not available"
    return toggle_states.inlay_hints[false]
  end

  -- Check if any LSP server is attached to this buffer
  local clients = vim.lsp.get_clients { bufnr = bufnr }
  if #clients == 0 then
    return toggle_states.inlay_hints[false]
  end

  -- Call `is_enabled()` safely
  local success, is_enabled = pcall(vim.lsp.inlay_hint.is_enabled, { bufnr = bufnr })

  if not success then
    print("❌ Error checking inlay hint state:" .. is_enabled)
    return toggle_states.inlay_hints[false]
  end

  return toggle_states.inlay_hints[is_enabled]
end

M.mini_explorer = function()
  if vim.bo.ft == "minifiles" then
    MiniFiles.close()
  else
    local file = vim.api.nvim_buf_get_name(0)
    local file_exists = vim.fn.filereadable(file) ~= 0
    MiniFiles.open(file_exists and file or nil)
    MiniFiles.reveal_cwd()
  end
end

M.mini_map = function()
  require("mini.map").toggle()
end

M.mini_map_focus = function()
  require("mini.map").toggle_focus()
end

vim.g.folds_open = true
M.folds = function()
  if vim.g.folds_open then
    vim.cmd "normal! zM"
    vim.notify("Folds closed", vim.log.levels.INFO)
  else
    vim.cmd "normal! zR"
    vim.notify("Folds opened", vim.log.levels.INFO)
  end
  vim.g.folds_open = not vim.g.folds_open
end

return M
