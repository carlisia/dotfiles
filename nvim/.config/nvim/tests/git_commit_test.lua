local T = dofile(vim.fn.stdpath "config" .. "/tests/lib.lua")

T.run {
  {
    "Enter in a commit list shows the commit and runs nothing that writes",
    function()
      for _, name in ipairs { "git_log_file", "git_log_line" } do
        local source = Snacks.picker.config.get { source = name }
        local ran, real = {}, vim.system
        vim.system = function(cmd)
          ran[#ran + 1] = table.concat(cmd, " ")
          return {
            wait = function()
              return { code = 0, stdout = "commit abc1234\n\n    A message\n", stderr = "" }
            end,
          }
        end
        source.confirm(
          { close = function() end },
          { commit = "abc1234", cwd = T.dir, file = "a.lua", files = { "a.lua" } }
        )
        vim.system = real
        assert(#ran == 1 and ran[1]:find("git show", 1, true) == 1, vim.inspect(ran))
        assert(T.lines():find("A message", 1, true), T.lines())
        T.keys "q"
      end
    end,
  },
  {
    "putting a file back asks first and leaves the index alone",
    function()
      local util, ran, question, yes = Snacks.picker.util, nil, nil, nil
      local confirm, cmd = util.confirm, util.cmd
      util.confirm = function(prompt, fn)
        question, yes = prompt, fn
      end
      util.cmd = function(args)
        ran = table.concat(args, " ")
      end
      require("utils.git_commit").restore(
        { close = function() end },
        { commit = "abc1234", cwd = T.dir, file = T.dir .. "/a.lua" }
      )
      assert(question:find("a.lua back to abc1234", 1, true), question)
      assert(not ran, "it ran before the answer")
      yes()
      util.confirm, util.cmd = confirm, cmd
      assert(ran:find("git restore --source=abc1234 --worktree", 1, true) == 1, ran)
    end,
  },
}
