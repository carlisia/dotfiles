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
  {
    "every Obsidian key names a subcommand that exists",
    function()
      local commands = vim.fn.stdpath "data" .. "/lazy/obsidian.nvim/lua/obsidian/commands/"
      for key, entry in pairs(require("utils.lsp_bindings_markdown").obsidian_workflows) do
        local name = type(entry[1]) == "string" and entry[1]:match "Obsidian (%S-)[%s<]"
        assert(not name or vim.uv.fs_stat(commands .. name .. ".lua"), ("%s runs %s"):format(key, entry[1]))
      end
    end,
  },
  {
    "the note keys work in a buffer that is no note",
    function()
      vim.cmd.enew()
      for _, key in ipairs { "on", "odt", "os", "wi" } do
        assert(
          vim.fn.maparg("<leader>" .. key, "n") ~= "" or vim.fn.maparg("<leader>" .. key, "n", false, true).callback,
          key
        )
      end
    end,
  },
  {
    "the quickfix toggle keeps a search's results",
    function()
      vim.fn.setqflist({}, " ", { title = "grep", items = { { text = "found" } } })
      T.keys "\\Q"
      T.wait(200)
      assert(vim.fn.getqflist({ title = 0 }).title == "grep", vim.fn.getqflist({ title = 0 }).title)
      assert(vim.bo.buftype == "quickfix", "the list is not open")
    end,
  },
}
