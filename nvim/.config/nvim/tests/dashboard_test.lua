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
    "a file opens from the explorer over the dashboard when the tab bar lists only a wiped buffer",
    function()
      local path = open "file.txt"
      vim.cmd "bdelete"
      assert(shown(), "shown: " .. vim.bo.filetype)
      local wiped = vim.api.nvim_create_buf(false, true)
      vim.api.nvim_buf_delete(wiped, { force = true })
      vim.t.bufs = { wiped }
      require("mini.files").open(path, false)
      T.wait(300)
      MiniFiles.go_in { close_on_file = true }
      T.wait(300)
      assert(vim.api.nvim_buf_get_name(0) == path, "shown: " .. vim.api.nvim_buf_get_name(0))
      assert(vim.deep_equal(vim.t.bufs, { vim.api.nvim_get_current_buf() }), vim.inspect(vim.t.bufs))
    end,
  },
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
    "the dashboard has no indent guide",
    function()
      vim.cmd "silent! %bwipeout!"
      open "file.txt"
      vim.cmd "bdelete"
      assert(shown() and vim.b.miniindentscope_disable)
    end,
  },
  {
    "a picture shows only while all of its lines are on the screen",
    function()
      vim.cmd "silent! %bwipeout!"
      vim.o.columns, vim.o.lines = 160, 10
      open "file.txt"
      vim.cmd "bdelete"
      assert(shown())
      local function pictures()
        -- Neovim sends this from its main loop, which does not run during a test.
        vim.api.nvim_exec_autocmds("WinScrolled", {})
        local seen, hidden = 0, 0
        for _, win in ipairs(vim.api.nvim_list_wins()) do
          local config = vim.api.nvim_win_get_config(win)
          if config.relative == "win" and config.bufpos then
            local first, last = config.bufpos[1] + 1, config.bufpos[1] + config.height
            local fits = first >= vim.fn.line "w0" and last < vim.fn.line "w0" + vim.api.nvim_win_get_height(0)
            assert(fits ~= config.hide, ("lines %d-%d, hidden: %s"):format(first, last, tostring(config.hide)))
            seen, hidden = seen + (fits and 1 or 0), hidden + (fits and 0 or 1)
          end
        end
        return seen, hidden
      end
      vim.cmd "normal! gg"
      local seen, hidden = pictures()
      assert(seen == 1 and hidden == 1, ("at the top: %d seen, %d hidden"):format(seen, hidden))
      vim.cmd "normal! G"
      vim.cmd "normal! zb"
      seen, hidden = pictures()
      assert(seen == 0 and hidden == 2, ("at the end: %d seen, %d hidden"):format(seen, hidden))
      vim.cmd "bwipeout"
    end,
  },
  {
    "a narrow window leaves out the pictures and the blank lines of the menu",
    function()
      vim.o.lines = 50
      for columns, wide in pairs { [139] = false, [140] = true } do
        vim.cmd "silent! %bwipeout!"
        vim.o.columns = columns
        open "file.txt"
        vim.cmd "bdelete"
        assert(shown())
        local pictures = vim.tbl_filter(function(win)
          return vim.api.nvim_win_get_config(win).bufpos ~= nil
        end, vim.api.nvim_list_wins())
        local gap = vim.fn.search "New File" - vim.fn.search("Find File", "w")
        assert(
          #pictures == (wide and 2 or 0) and gap == (wide and 2 or 1),
          ("%d: %d, %d"):format(columns, #pictures, gap)
        )
      end
      vim.cmd "silent! %bwipeout!"
    end,
  },
  {
    "no terminal of the dashboard says that its process exited",
    function()
      vim.cmd "silent! %bwipeout!"
      vim.o.columns = 160
      -- A folder that no dashboard has been drawn in: Snacks keeps the output of a command by
      -- folder, and whether a folder is a repository, and then runs nothing.
      local before, repo = vim.fn.getcwd(), T.dir .. "/work/repo"
      vim.fn.mkdir(repo, "p")
      vim.system({ "git", "init", "-q", repo }):wait()
      vim.cmd("noautocmd cd " .. vim.fn.fnameescape(repo))
      local ended, namespace = 0, vim.api.nvim_create_namespace "nvim.terminal.exitmsg"
      local counter = vim.api.nvim_create_autocmd("TermClose", {
        callback = function()
          ended = ended + 1
        end,
      })
      open "file.txt"
      vim.cmd "bdelete"
      assert(shown())
      T.wait(5000, function()
        return ended == 3
      end)
      T.wait(300)
      vim.api.nvim_del_autocmd(counter)
      vim.cmd("noautocmd cd " .. vim.fn.fnameescape(before))
      for _, buf in ipairs(vim.api.nvim_list_bufs()) do
        if vim.bo[buf].filetype == "snacks_dashboard" then
          assert(#vim.api.nvim_buf_get_extmarks(buf, namespace, 0, -1, {}) == 0, "it says so")
        end
      end
      assert(ended == 3, "commands that ran, of two pictures and git: " .. ended)
      vim.cmd "silent! %bwipeout!"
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
