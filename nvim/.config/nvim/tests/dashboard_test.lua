local T = dofile(vim.fn.stdpath "config" .. "/tests/lib.lua")

-- The dashboard opens only where someone can see it.
vim.api.nvim_list_uis = function()
  return { {} }
end

local function open(name)
  local path = vim.fn.resolve(T.dir) .. "/work/" .. name
  T.write(path, "text\n")
  vim.cmd.edit(path)
  return path
end

local function shown()
  T.wait(300)
  return vim.bo.filetype == "snacks_dashboard"
end

local tests = {}
for _, case in ipairs {
  {
    "the buffer key",
    function()
      require("nvchad.tabufline").close_buffer()
    end,
  },
  {
    "snacks",
    function()
      Snacks.bufdelete()
    end,
  },
  { ":bdelete", vim.cmd.bdelete },
  { ":bwipeout", vim.cmd.bwipeout },
} do
  local name, close = case[1], case[2]
  tests[#tests + 1] = {
    "closing the last file with " .. name .. " shows the dashboard, with that file as the latest",
    function()
      open "first.txt"
      local last = open "last.txt"
      close()
      assert(not shown(), "the dashboard took the place of an open file")
      vim.cmd.buffer(vim.fn.bufnr "first.txt")
      close()
      assert(shown(), "shown: " .. vim.bo.filetype)
      assert(vim.fs.basename(vim.v.oldfiles[1]) == "first.txt" and vim.v.oldfiles[2] == last, vim.v.oldfiles[1])
    end,
  }
end

vim.list_extend(tests, {
  {
    "the dashboard has no tab bar and no fold column, and the next file has both back",
    function()
      open "file.txt"
      vim.o.showtabline, vim.o.foldcolumn = 2, "2"
      vim.cmd "bdelete"
      assert(shown() and vim.o.showtabline == 0 and vim.wo.foldcolumn == "0", vim.wo.foldcolumn)
      open "next.txt"
      assert(vim.o.showtabline == 2 and vim.wo.foldcolumn == "2", vim.wo.foldcolumn)
      assert(vim.wo.foldenable, "folds stayed off")
    end,
  },
  {
    "a page with unsaved text and no name stays when the last file closes",
    function()
      open "file.txt"
      vim.cmd "enew"
      vim.api.nvim_buf_set_lines(0, 0, -1, false, { "mine" })
      vim.cmd "bdelete file.txt"
      assert(not shown() and T.lines() == "mine", T.lines())
      vim.cmd "silent! %bwipeout!"
    end,
  },
  {
    "a new empty page is no dashboard",
    function()
      open "file.txt"
      vim.cmd "enew"
      assert(not shown())
    end,
  },
})
T.run(tests)
