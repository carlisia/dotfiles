local T = dofile(vim.fn.stdpath "config" .. "/tests/lib.lua")

-- A Neovim of its own that takes keys as a terminal sends them, so insert mode and its
-- events run as they do for a user.
local child = vim.fn.jobstart({ "nvim", "--embed", "--headless", "-i", "NONE" }, {
  rpc = true,
  env = { XDG_CACHE_HOME = T.dir .. "/child-cache", XDG_STATE_HOME = T.dir .. "/child-state" },
})

local function lua(code)
  return vim.rpcrequest(child, "nvim_exec_lua", code, {})
end

-- Types keys one at a time, with a pause after each for the menu to settle.
local function type_keys(...)
  for _, key in ipairs { ... } do
    vim.rpcrequest(child, "nvim_input", key)
    T.wait(200)
  end
end

-- The words the open menu lists, or nil when it is closed.
local function menu()
  return lua [[
    local cmp = require "cmp"
    if not cmp.visible() then
      return nil
    end
    return vim.tbl_map(function(e) return e.word end, cmp.get_entries())
  ]]
end

local function closed()
  local words = menu()
  return words == nil or words == vim.NIL
end

-- Opens a Markdown file that holds text, in insert mode at the space before "see".
local function start()
  type_keys "<Esc>"
  lua [[
    vim.cmd "edit! words.md"
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "project see what" })
    vim.api.nvim_win_set_cursor(0, { 1, 8 })
  ]]
  T.wait(500)
  type_keys "i"
end

T.run {
  {
    "one typed character lists snippets",
    function()
      start()
      type_keys "g"
      -- The first menu of a new Neovim waits for the plugins to load.
      T.wait(5000, function()
        return not closed()
      end)
      assert(not closed(), "the menu is closed")
      assert(vim.tbl_contains(menu(), "go"), vim.inspect(menu()))
    end,
  },
  {
    "the first character typed after a jump lists snippets",
    function()
      start()
      type_keys("g", "<Esc>")
      lua [[
        vim.api.nvim_buf_set_lines(0, 1, -1, false, { "another line here" })
        vim.api.nvim_win_set_cursor(0, { 2, 8 })
      ]]
      type_keys("i", "g")
      assert(not closed(), "the menu is closed")
    end,
  },
  {
    "accepting a snippet leaves the menu closed",
    function()
      start()
      type_keys("g", "o", "<C-n>", "<CR>")
      assert(lua "return vim.api.nvim_buf_line_count(0)" > 1, "no snippet was expanded")
      assert(closed(), vim.inspect(menu()))
    end,
  },
  {
    "deleting the whole word closes the menu",
    function()
      start()
      type_keys "g"
      assert(not closed(), "the menu never opened")
      type_keys "<BS>"
      assert(closed(), "after one: " .. vim.inspect(menu()))
      type_keys("g", "o", "<BS>", "<BS>")
      assert(closed(), "after two: " .. vim.inspect(menu()))
      type_keys("g", "o", "<C-w>")
      assert(closed(), "after <C-w>: " .. vim.inspect(menu()))
    end,
  },
  {
    "deleting part of a word keeps the menu, and typing after a full delete opens it",
    function()
      start()
      type_keys("g", "o", "<BS>")
      assert(not closed(), "closed with one character left")
      type_keys("<BS>", "g")
      assert(not closed(), "closed after typing again")
    end,
  },
  {
    "moving the cursor back to the start of the word closes the menu",
    function()
      start()
      type_keys "g"
      assert(not closed(), "the menu never opened")
      type_keys "<Left>"
      assert(closed(), vim.inspect(menu()))
    end,
  },
}
