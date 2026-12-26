local T = dofile(vim.fn.stdpath "config" .. "/tests/lib.lua")

-- The statusline as a screen width cells wide draws it for the file at path.
local function bar(path, width)
  T.write(path, "")
  vim.cmd.edit(vim.fn.fnameescape(path))
  return vim.api.nvim_eval_statusline(vim.o.statusline, { maxwidth = width }).str
end

T.run {
  {
    "a file in the working directory shows its folder from there",
    function()
      local line = bar(T.dir .. "/work/lua/utils/a.lua", 200)
      assert(line:find(" lua/utils  ", 1, true), line)
      assert(not line:find(T.dir, 1, true), line)
    end,
  },
  {
    "a file at the top of the working directory shows no folder",
    function()
      local line = bar(T.dir .. "/work/top.lua", 200)
      assert(not line:find(" . ", 1, true) and not line:find(T.dir, 1, true), line)
    end,
  },
  {
    "a hidden folder keeps its dot",
    function()
      local line = bar(T.dir .. "/work/.github/a.lua", 200)
      assert(line:find(" .github ", 1, true), line)
    end,
  },
  {
    "a file outside the working directory shows its folder from ~",
    function()
      local line = bar(T.dir .. "/home/code/site/a.lua", 200)
      assert(line:find(" ~/code/site ", 1, true), line)
      assert(not line:find(T.dir, 1, true), line)
    end,
  },
  {
    "a bar wider than the screen cuts the head of the path and nothing else",
    function()
      local folder = "/home/code/src/github.com/someone/" .. ("deep/"):rep(12) .. "site"
      local wide = bar(T.dir .. folder .. "/a.lua", 400)
      local line = bar(T.dir .. folder .. "/a.lua", 80)
      assert(vim.api.nvim_strwidth(line) <= 80, line)
      assert(line:find("NORMAL", 1, true), line)
      assert(line:find("<", 1, true) and line:find("deep/site ", 1, true), line)
      -- What follows the path is whole: the bar ends as the bar with room to spare does.
      local tail = wide:match("a%.lua.*$"):gsub("%s+", " ")
      assert(line:gsub("%s+", " "):sub(-#tail) == tail, line .. "\n" .. wide)
    end,
  },
  {
    "a percent sign in a folder name is shown as it is",
    function()
      local line = bar(T.dir .. "/work/50%off/a.lua", 200)
      assert(line:find(" 50%off ", 1, true), line)
    end,
  },
}
