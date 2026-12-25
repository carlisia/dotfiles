local T = dofile(vim.fn.stdpath "config" .. "/tests/lib.lua")

T.run {
  {
    "a file git does not know gets a plain message",
    function()
      vim.cmd.edit(T.dir .. "/work/a.lua")
      for _, key in ipairs { "<leader>gb", "<leader>gL" } do
        T.notes = {}
        T.keys(key)
        T.wait(300)
        assert(T.said "Git has no commits of this file", key)
      end
    end,
  },
  {
    "the line's log follows the line to where the commit had it",
    function()
      vim.fn.mkdir(T.dir .. "/work/.git", "p")
      T.write(T.dir .. "/work/b.lua", "new\nold\n")
      vim.cmd.edit(T.dir .. "/work/b.lua")
      local real, list, asked = vim.system, Snacks.picker.git_log_file, nil
      local sha = ("a"):rep(40)
      vim.system = function()
        return {
          wait = function()
            return { code = 0, stdout = sha .. " 1 2 1\nauthor A\nfilename b.lua\n\told\n" }
          end,
        }
      end
      Snacks.picker.git_log_file = function(opts)
        asked = {}
        local git = require "snacks.picker.source.git"
        local log = git.log
        git.log = function(o)
          asked = o
        end
        opts.finder({}, {})
        git.log = log
      end
      require("utils.git_line").log()
      vim.system, Snacks.picker.git_log_file = real, list
      assert(vim.deep_equal(asked.cmd_args, { sha, "-L1,+1:b.lua" }), vim.inspect(asked))
    end,
  },
}
