local T = dofile(vim.fn.stdpath "config" .. "/tests/lib.lua")
local sessions = require "utils.folder_session"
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
  for _, file in ipairs { ... } do
    vim.cmd.edit(file)
  end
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
}
