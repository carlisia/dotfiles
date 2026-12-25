local T = dofile(vim.fn.stdpath "config" .. "/tests/lib.lua")

T.run {
  {
    "adding a session under a name in use keeps the one there",
    function()
      local file = vim.fn.stdpath "data" .. "/session/work"
      vim.fn.mkdir(vim.fs.dirname(file), "p")
      vim.fn.input = function()
        return "work"
      end
      vim.cmd.edit(T.dir .. "/work/one.txt")
      T.keys "<leader>-a"
      local first = assert(T.read(file), "no session was written")
      vim.cmd.edit(T.dir .. "/work/two.txt")
      T.keys "<leader>-a"
      assert(T.read(file) == first, "the session was replaced")
      assert(T.said "already exists")
    end,
  },
  {
    "substitution takes a / as text, and a bad pattern leaves no highlight",
    function()
      vim.cmd.enew()
      for _, case in ipairs { { "a/b", "c/d", "c/d keep" }, { "\\(", "x", "c/d keep" } } do
        if case[1] == "a/b" then
          vim.api.nvim_buf_set_lines(0, 0, -1, false, { "a/b keep" })
        end
        local answers = { case[1], case[2] }
        vim.ui.input = function(_, done)
          done(table.remove(answers, 1))
        end
        pcall(T.keys, "<leader>f%")
        T.wait(600)
        assert(T.lines() == case[3], T.lines())
        assert(#vim.fn.getmatches() == 0, "a highlight is left")
      end
    end,
  },
}
