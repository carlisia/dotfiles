local T = dofile(vim.fn.stdpath "config" .. "/tests/lib.lua")

-- Neovim's own setting leaves out files under /private, where the folders of the tests are.
local SHADA = [[--cmd "set shada='100,<50,s10,h" -i "$1/main.shada"]]

-- Opens a file in a Neovim of its own, closes it with the Lua code close, and quits. What it
-- prints is the recent files of the Neovim after it.
local function start(name, close)
  T.write(T.dir .. "/" .. name .. "/closed.txt", "text\n")
  T.write(
    T.dir .. "/" .. name .. "/close.lua",
    ([[vim.defer_fn(function()
    vim.cmd.edit "closed.txt"
    vim.defer_fn(function()
      %s
      vim.defer_fn(function() vim.cmd "qa!" end, 300)
    end, 300)
  end, 1500)]]):format(close)
  )
  T.write(
    T.dir .. "/" .. name .. "/list.lua",
    [[for _, file in ipairs(vim.v.oldfiles) do io.stdout:write(vim.fs.basename(file) .. " ") end]]
  )
  local script = ([[cd "$1"
    nvim --headless SHADA -c "luafile close.lua" >/dev/null 2>&1
    nvim --clean --headless SHADA -c "luafile list.lua" -c "qa!" 2>/dev/null]]):gsub("SHADA", function()
    return SHADA
  end)
  return T.start(script, name)
end

local cases = {
  { "left open", "" },
  { "closed with the buffer key", [[require("nvchad.tabufline").close_buffer()]] },
  { "closed by snacks", "Snacks.bufdelete()" },
  { "closed with :bdelete", [[vim.cmd "bdelete"]] },
  { "closed with :bwipeout", [[vim.cmd "bwipeout"]] },
}

-- All of them start at once, and each test waits for its own.
local tests = {}
for i, case in ipairs(cases) do
  local child = start("recent-" .. case[1]:gsub("%W", "-"), case[2])
  tests[i] = {
    "a file " .. case[1] .. " is a recent file at the next start",
    function()
      local out = child:wait().stdout
      assert(out:find("closed.txt", 1, true), "the recent files: " .. out)
    end,
  }
end
T.run(tests)
