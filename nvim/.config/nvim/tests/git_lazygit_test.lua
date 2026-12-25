local T = dofile(vim.fn.stdpath "config" .. "/tests/lib.lua")

-- What the key gives Snacks.lazygit, without starting lazygit.
local function opened(key)
  local real, given = Snacks.lazygit, nil
  Snacks.lazygit = function(opts)
    given = opts
  end
  T.keys(key)
  Snacks.lazygit = real
  return assert(given, key .. " opened nothing")
end

T.run {
  {
    "lazygit opens on the file's repository and gets every Escape",
    function()
      vim.fn.mkdir(T.dir .. "/work/repo/.git", "p")
      vim.cmd.edit(T.dir .. "/work/repo/a.lua")
      for _, key in ipairs { "<leader>gg", "<leader>gl" } do
        local opts = opened(key)
        assert(opts.cwd == T.dir .. "/work/repo", tostring(opts.cwd))
        assert(opts.win.keys.term_normal == false)
      end
      assert(opened("<leader>gl").args[1] == "log")
    end,
  },
  {
    "files with unsaved text are named, and saved ones are not",
    function()
      vim.cmd.edit(T.dir .. "/work/repo/a.lua")
      opened "<leader>gg"
      assert(not T.said "Unsaved", vim.inspect(T.notes))
      vim.api.nvim_buf_set_lines(0, 0, -1, false, { "text" })
      opened "<leader>gg"
      assert(T.said "not in lazygit: a.lua", vim.inspect(T.notes))
    end,
  },
}
