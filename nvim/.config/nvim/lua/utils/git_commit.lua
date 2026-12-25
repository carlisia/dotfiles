local M = {}

--- Shows what a commit did to a file, in a window that q closes.
--- @param item { commit: string, cwd: string, files: string[] } files holds the file's name now and its earlier ones
function M.show(item)
  local cmd = { "git", "show", "--no-color", "--no-ext-diff", "--no-show-signature", "-M", item.commit, "--" }
  local res = vim.system(vim.list_extend(cmd, item.files), { cwd = item.cwd, text = true }):wait()
  if res.code ~= 0 then
    vim.notify(vim.trim(res.stderr), vim.log.levels.ERROR)
    return
  end
  Snacks.win {
    text = res.stdout,
    ft = "git",
    title = (" %s "):format(item.commit),
    title_pos = "center",
    border = "rounded",
    width = 0.8,
    height = 0.8,
    bo = { modifiable = false },
  }
end

--- Puts a file back to its version in a commit, after a question. The index is left alone.
--- @param item { commit: string, cwd: string, file: string }
function M.restore(picker, item)
  local question = ("Put %s back to %s? Later edits are lost"):format(vim.fs.basename(item.file), item.commit)
  Snacks.picker.util.confirm(question, function()
    picker:close()
    local cmd = { "git", "restore", "--source=" .. item.commit, "--worktree", "--", item.file }
    Snacks.picker.util.cmd(cmd, function()
      vim.notify(("%s is as it was in %s"):format(vim.fs.basename(item.file), item.commit))
      vim.cmd.checktime()
    end, { cwd = item.cwd })
  end)
end

return M
