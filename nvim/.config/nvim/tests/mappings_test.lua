local T = dofile(vim.fn.stdpath "config" .. "/tests/lib.lua")

T.run {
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
    "substitution with nothing removes, asks no second question for a word not there, and stays put",
    function()
      vim.cmd.enew()
      vim.api.nvim_buf_set_lines(0, 0, -1, false, { "one sum", "two", "three sum" })
      vim.api.nvim_win_set_cursor(0, { 2, 1 })
      local answers, asked = {}, 0
      vim.ui.input = function(_, done)
        asked = asked + 1
        done(answers[asked])
      end
      answers = { "zebra", "x" }
      T.keys "<leader>f%"
      assert(asked == 1 and T.said "Not in this file: zebra", asked)
      answers, asked = { " sum", "" }, 0
      T.keys "<leader>f%"
      T.wait(500)
      assert(T.lines() == "one\ntwo\nthree", T.lines())
      assert(vim.api.nvim_win_get_cursor(0)[1] == 2, "the cursor moved")
      answers, asked = { "one" }, 0
      T.keys "<leader>f%"
      assert(T.lines() == "one\ntwo\nthree" and #vim.fn.getmatches() == 0, T.lines())
    end,
  },
  {
    "going to the other buffer with none open says so",
    function()
      vim.cmd "%bwipeout!"
      T.keys "<leader>bt"
      assert(T.said "No other file to go to")
    end,
  },
  {
    "a restart stopped by unsaved text leaves the open session open",
    function()
      vim.cmd.edit(T.dir .. "/work/one.txt")
      vim.api.nvim_buf_set_lines(0, 0, -1, false, { "draft" })
      vim.v.this_session = T.dir .. "/work-session"
      T.keys "\\R"
      assert(T.said "Not restarted", "it restarted")
      assert(vim.v.this_session == T.dir .. "/work-session", vim.v.this_session)
      vim.v.this_session = ""
      vim.cmd "bwipeout!"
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
