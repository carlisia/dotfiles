local T = dofile(vim.fn.stdpath "config" .. "/tests/lib.lua")
local sessions = require "utils.folder_session"
local session_file = require "utils.session_file"
local store = vim.fn.stdpath "state" .. "/folder_sessions"
local shop, blog = vim.fn.resolve(T.dir) .. "/shop", vim.fn.resolve(T.dir) .. "/blog"

for _, file in ipairs { "/shop/a.txt", "/shop/b.txt", "/blog/c.txt" } do
  T.write(vim.fn.resolve(T.dir) .. file, "text\n")
end

local function files()
  local names = {}
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.bo[buf].buflisted and vim.api.nvim_buf_get_name(buf) ~= "" then
      names[#names + 1] = vim.fs.basename(vim.api.nvim_buf_get_name(buf))
    end
  end
  table.sort(names)
  return table.concat(names, " ")
end

local function work(folder, ...)
  vim.cmd "silent! %bwipeout!"
  vim.v.this_session = ""
  vim.fn.chdir(folder)
  session_file.begin()
  for _, file in ipairs { ... } do
    vim.cmd.edit(file)
  end
end

-- Starts from no session at all.
local function clean()
  for _, dir in ipairs { store, MiniSessions.config.directory } do
    for name in vim.fs.dir(dir) do
      vim.fn.delete(dir .. "/" .. name)
    end
  end
end

-- Leaves a layout of folder that another Neovim has just saved, holding one file.
local function beside(folder, name)
  work(folder, "a.txt")
  sessions.write()
  local mine = sessions.layouts(folder)[1]
  local text = T.read(mine.path):gsub("a%.txt", name)
  vim.uv.fs_unlink(mine.path)
  T.write(mine.path .. name, text)
end

vim.api.nvim_exec_autocmds("UIEnter", { group = "FolderSession" })

T.run {
  {
    "each folder gets its own layout back, and no session is left open",
    function()
      work(shop, "a.txt", "b.txt")
      sessions.write()
      work(blog, "c.txt")
      sessions.write()
      assert(vim.v.this_session == "", vim.v.this_session)
      sessions.open(shop)
      assert(files() == "a.txt b.txt" and vim.fn.getcwd() == shop, files() .. " " .. vim.fn.getcwd())
      assert(vim.v.this_session == "", vim.v.this_session)
      sessions.last()
      assert(files() == "a.txt b.txt", files())
    end,
  },
  {
    "going to another project keeps the layout left behind",
    function()
      work(shop, "b.txt")
      sessions.open(blog)
      assert(files() == "c.txt", files())
      sessions.open(shop)
      assert(files() == "b.txt", files())
    end,
  },
  {
    "unsaved text is named before another project takes its place",
    function()
      work(shop, "a.txt")
      vim.api.nvim_buf_set_lines(0, 0, -1, false, { "draft" })
      vim.ui.select = function(_, opts, choose)
        T.prompt = opts.prompt
        choose "No"
      end
      sessions.open(blog)
      assert(T.prompt:find "^Save a.txt, and open " and files() == "a.txt" and T.lines() == "draft", T.prompt)
    end,
  },
  {
    "a named session of the folder is opened when it is the newest",
    function()
      vim.uv.sleep(1100)
      work(shop, "a.txt")
      MiniSessions.write("shop work", { verbose = false })
      work(blog, "c.txt")
      sessions.open(shop)
      assert(vim.fs.basename(vim.v.this_session) == "shop work", vim.v.this_session)
    end,
  },
  {
    "a folder with no session says so and opens no other project",
    function()
      vim.fn.mkdir(T.dir .. "/new", "p")
      work(T.dir .. "/new")
      sessions.last()
      assert(T.said "No session for" and files() == "", files())
    end,
  },
  {
    "a terminal is left out, since opening the session would run it again",
    function()
      work(shop, "a.txt", "b.txt")
      vim.cmd "split | terminal sleep 60"
      sessions.write()
      vim.cmd "silent! %bwipeout!"
      sessions.open(shop)
      for _, buf in ipairs(vim.api.nvim_list_bufs()) do
        assert(vim.bo[buf].buftype ~= "terminal", vim.api.nvim_buf_get_name(buf))
      end
      assert(vim.o.sessionoptions:find "terminal", vim.o.sessionoptions)
    end,
  },
  {
    "two Neovims in one folder keep a layout each, and the way back asks which",
    function()
      clean()
      beside(shop, "b.txt")
      work(shop, "a.txt")
      session_file.since = 0
      sessions.write()
      assert(#sessions.layouts(shop) == 2, vim.inspect(sessions.layouts(shop)))
      vim.ui.select = function(items, opts, choose)
        T.prompt = opts.prompt .. " " .. table.concat(vim.tbl_map(opts.format_item, items), " ")
        choose(items[2])
      end
      sessions.last()
      assert(T.prompt:find "in 2 Neovims.*a.txt.*b.txt" and files() == "b.txt", T.prompt .. files())
    end,
  },
  {
    "layouts from one Neovim after another open the newest without a question",
    function()
      clean()
      beside(shop, "b.txt")
      vim.uv.fs_utime(sessions.layouts(shop)[1].path, 1000, 1000)
      work(shop, "a.txt")
      sessions.write()
      vim.ui.select = function()
        error "it asked"
      end
      sessions.last()
      assert(files() == "a.txt" and #sessions.layouts(shop) == 2, files())
    end,
  },
  {
    "a folder keeps ten layouts, and one of each set of files",
    function()
      clean()
      for i = 1, 14 do
        beside(shop, "old" .. i)
        vim.uv.fs_utime(sessions.layouts(shop)[1].path, 1000 + i, 1000 + i)
      end
      beside(shop, "a.txt")
      work(shop, "a.txt")
      sessions.write()
      local found = sessions.layouts(shop)
      assert(#found == 10 or #found == 9, #found)
      assert(#vim.tbl_filter(function(layout)
        return layout.files[1] == "a.txt"
      end, found) == 1, vim.inspect(found))
    end,
  },
  {
    "a named session another Neovim saved or deleted stays as it left it",
    function()
      clean()
      work(shop, "a.txt")
      MiniSessions.write("both", { verbose = false })
      local path = MiniSessions.config.directory .. "/both"
      T.write(path, T.read(path):gsub("a%.txt", "b.txt") .. "\n")
      local theirs = T.read(path)
      MiniSessions.write(nil, { verbose = false })
      assert(T.read(path) == theirs and #sessions.layouts(shop) == 1, #sessions.layouts(shop))
      vim.fn.delete(path)
      MiniSessions.write(nil, { verbose = false })
      assert(T.read(path) == nil and T.said "without a name", "the deleted session came back")
    end,
  },
  {
    "a layout that cannot be written leaves the old file and says so",
    function()
      clean()
      work(shop, "a.txt")
      sessions.write()
      local layout = sessions.layouts(shop)[1]
      local before = T.read(layout.path)
      vim.uv.fs_chmod(store, tonumber("555", 8))
      vim.cmd.edit "b.txt"
      sessions.write()
      vim.uv.fs_chmod(store, tonumber("755", 8))
      assert(T.read(layout.path) == before and T.said "The layout was not saved", "silent or changed")
      for name in vim.fs.dir(store) do
        assert(name:sub(1, 1) ~= ".", "a part was left behind: " .. name)
      end
    end,
  },
  {
    "a damaged layout is left out for the whole one before it, and named",
    function()
      clean()
      beside(shop, "b.txt")
      vim.uv.fs_utime(sessions.layouts(shop)[1].path, 1000, 1000)
      beside(shop, "a.txt")
      local newest = sessions.layouts(shop)[1]
      T.write(newest.path, T.read(newest.path):sub(1, 300))
      work(shop)
      sessions.last()
      assert(files() == "b.txt" and T.said "damaged", files())
    end,
  },
  {
    "a folder reached through a link, and one with a very long name, have their layout",
    function()
      clean()
      work(shop, "a.txt")
      sessions.write()
      vim.uv.fs_symlink(shop, T.dir .. "/link")
      work(blog)
      sessions.open(T.dir .. "/link")
      assert(files() == "a.txt", files())
      local long = vim.fn.resolve(T.dir) .. "/" .. ("x"):rep(250)
      T.write(long .. "/d.txt", "text\n")
      work(long, "d.txt")
      sessions.write()
      work(blog)
      sessions.open(long)
      assert(files() == "d.txt", files())
    end,
  },
}
