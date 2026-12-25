local M = {}

--- Opens lazygit on the repository of the current file, or on the one Neovim was started in
--- when the file is in none. It works on the files as they are on disk, so files with
--- unsaved text are named.
--- @param args? string[]
function M.open(args)
  local unsaved = {}
  for _, buf in ipairs(vim.fn.getbufinfo { bufmodified = 1 }) do
    if vim.bo[buf.bufnr].buftype == "" and buf.name ~= "" then
      unsaved[#unsaved + 1] = vim.fs.basename(buf.name)
    end
  end
  Snacks.lazygit {
    args = args,
    cwd = Snacks.git.get_root(vim.uv.fs_realpath(vim.api.nvim_buf_get_name(0))),
    -- Escape goes to lazygit, however fast it is pressed. A Snacks terminal takes the second of
    -- two quick ones to leave Terminal mode, where lazygit looks the same and gets no keys.
    win = { keys = { term_normal = false } },
  }
  if #unsaved > 0 then
    vim.notify("Unsaved, so not in lazygit: " .. table.concat(unsaved, ", "), vim.log.levels.WARN)
  end
end

return M
