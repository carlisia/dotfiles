-- Keep an open mini.files explorer current with the file system. mini.files reads a
-- directory only when it draws it, so a file another program creates while the explorer
-- is open, such as one an agent writes, stays hidden until the explorer is reopened.
--
-- Each directory the explorer shows is watched with a libuv fs_event handle. A change
-- syncs the explorer once its burst of events settles, unless a directory buffer holds
-- unsaved edits: MiniFiles.synchronize() would turn those into file system actions and
-- ask to apply them, so the explorer is left as it is until the edits are synced or
-- dropped.

local M = {}

local watchers = {} ---@type table<string, uv.uv_fs_event_t>
local timer = nil ---@type uv.uv_timer_t?

-- Wait this long after the last event before syncing, so a burst of writes, such as
-- a file and its rename into place, syncs once.
local settle_ms = 150

local function explorer_state()
  local ok, MiniFiles = pcall(require, "mini.files")
  if not ok then
    return nil
  end
  return MiniFiles.get_explorer_state()
end

-- The lines mini.files last drew in each of its buffers.
local drawn = {} ---@type table<integer, string[]>

-- Whether any directory buffer holds unsaved edits: its lines differ from the ones drawn.
-- mini.files keeps the buffers of directories navigated away from, and synchronizes those
-- too, so the ones no window shows count as well.
local function has_pending_edits()
  for buf, lines in pairs(drawn) do
    if not vim.api.nvim_buf_is_loaded(buf) then
      drawn[buf] = nil
    elseif not vim.deep_equal(lines, vim.api.nvim_buf_get_lines(buf, 0, -1, false)) then
      return true
    end
  end
  return false
end

local function sync()
  if explorer_state() == nil or has_pending_edits() then
    return
  end
  require("mini.files").synchronize()
end

local function on_change()
  if timer == nil then
    timer = vim.uv.new_timer()
  end
  timer:stop()
  timer:start(settle_ms, 0, vim.schedule_wrap(sync))
end

local function stop_all()
  for dir, handle in pairs(watchers) do
    handle:stop()
    handle:close()
    watchers[dir] = nil
  end
  if timer then
    timer:stop()
  end
end

-- Watch exactly the directories the explorer's windows show now.
local function rewatch()
  local state = explorer_state()
  if state == nil then
    stop_all()
    return
  end
  local want = {}
  for _, w in ipairs(state.windows) do
    if w.path and vim.fn.isdirectory(w.path) == 1 then
      want[w.path] = true
    end
  end
  for dir, handle in pairs(watchers) do
    if not want[dir] then
      handle:stop()
      handle:close()
      watchers[dir] = nil
    end
  end
  for dir in pairs(want) do
    if not watchers[dir] then
      local handle = vim.uv.new_fs_event()
      if
        handle
        and handle:start(dir, {}, function(err)
            if not err then
              on_change()
            end
          end)
          == 0
      then
        watchers[dir] = handle
      elseif handle then
        handle:close()
      end
    end
  end
end

local group = vim.api.nvim_create_augroup("mini_files_watch", { clear = true })

-- Opening the explorer and every directory buffer it draws, including on navigation,
-- can change which directories are shown.
vim.api.nvim_create_autocmd("User", {
  group = group,
  pattern = { "MiniFilesExplorerOpen", "MiniFilesBufferUpdate" },
  callback = function()
    vim.schedule(rewatch)
  end,
})

vim.api.nvim_create_autocmd("User", {
  group = group,
  pattern = "MiniFilesBufferUpdate",
  callback = function(args)
    local buf = args.data.buf_id
    drawn[buf] = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  end,
})

vim.api.nvim_create_autocmd("User", {
  group = group,
  pattern = "MiniFilesExplorerClose",
  callback = stop_all,
})

return M
