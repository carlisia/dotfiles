local T = dofile(vim.fn.stdpath "config" .. "/tests/lib.lua")
local online = require "utils.git_online"

--- Opens the file with git answering from a table, and returns the address asked for.
local function address(file, answers)
  local system, open, url = vim.system, vim.ui.open, nil
  vim.cmd.edit(vim.fn.fnameescape(file))
  vim.system = function(cmd)
    local out
    for part, answer in pairs(answers) do
      if table.concat(cmd, " "):find(part, 1, true) then
        out = answer
      end
    end
    return {
      wait = function()
        return { code = out and 0 or 1, stdout = out or "" }
      end,
    }
  end
  vim.ui.open = function(asked)
    url = asked
  end
  online.open()
  vim.system, vim.ui.open = system, open
  return url
end

T.run {
  {
    "a line keeps its place when lines around it changed",
    function()
      local old = "a\nb\nc\nd\n"
      local function map(new, line)
        return online.map_line(vim.text.diff(old, new, { result_type = "indices" }), line)
      end
      assert(map("x\ny\na\nb\nc\nd\n", 5) == 3, "lines added above")
      assert(map("x\ny\na\nb\nc\nd\n", 1) == 1, "an added line")
      assert(map("c\nd\n", 1) == 3, "lines removed above")
      assert(map("a\nB\nc\nd\n", 2) == 2, "a changed line")
      assert(map("a\nb\nc\nd\nx\n", 4) == 4, "a line added below")
    end,
  },
  {
    "a branch that was never pushed opens the main one, with names made safe",
    function()
      local file = T.dir .. "/work/a #1 note.md"
      T.write(file, "one\ntwo\n")
      local url = address(file, {
        ["symbolic-ref"] = "refs/remotes/origin/main\n",
        ["ls-files"] = "a #1 note.md\0",
        ["show"] = "two\n",
        ["get-url"] = "git@github.com:me/notes.git\n",
      })
      assert(url == "https://github.com/me/notes/blob/main/a%20%231%20note.md?plain=1#L1-L1", url)
    end,
  },
  {
    "a file that is not online is named, and nothing opens",
    function()
      local file = T.dir .. "/work/b.lua"
      T.write(file, "one\n")
      local url = address(file, { ["@{upstream}"] = "refs/remotes/origin/main\n" })
      assert(url == nil, url)
      assert(T.said "b.lua is not on origin/main yet", vim.inspect(T.notes))
    end,
  },
}
