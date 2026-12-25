-- mini.files' trash holds one entry per name: deleting a second README.md erases the first
-- one's copy, even when one synchronize deletes both. This keeps every deleted entry, each
-- in a folder of its own under stdpath("data")/mini.files/kept.
--
-- The entry is cloned rather than moved, because undoing a deletion in the explorer brings
-- it back from mini.files' own trash. A clone (cp -c) shares its disk blocks on APFS.

local M = {}

local data = vim.fn.stdpath "data" .. "/mini.files"
local kept = data .. "/kept"

-- Clones from into dir, a folder that does not exist yet, and reports a failure.
local function clone(from, dir)
  vim.fn.mkdir(dir, "p")
  local res = vim.system({ "cp", "-Rcp", from, dir .. "/" }, { text = true }):wait()
  if res.code ~= 0 then
    vim.notify(
      ("Only mini.files' trash holds %s, until another file of that name is deleted: %s"):format(
        from,
        vim.trim(res.stderr or "")
      ),
      vim.log.levels.ERROR
    )
  end
end

local group = vim.api.nvim_create_augroup("mini_files_keep", { clear = true })

-- Entries trashed while nothing kept them are cloned once, before a deletion can erase one.
vim.api.nvim_create_autocmd("User", {
  group = group,
  pattern = "MiniFilesExplorerOpen",
  callback = function()
    if not vim.uv.fs_stat(kept) and vim.uv.fs_stat(data .. "/trash") then
      clone(data .. "/trash", kept .. "/earlier")
    end
  end,
})

-- This event fires after each deletion and before the next one of the same synchronize.
vim.api.nvim_create_autocmd("User", {
  group = group,
  pattern = "MiniFilesActionDelete",
  callback = function(args)
    local to = args.data.to
    if to then
      clone(to, ("%s/%s-%d"):format(kept, os.date "%Y%m%d-%H%M%S", vim.uv.hrtime()))
    end
  end,
})

return M
