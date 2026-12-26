local T = dofile(vim.fn.stdpath "config" .. "/tests/lib.lua")

-- Starts a Neovim on a copy of the compiled themes changed by the shell command damage. What
-- it prints says whether its mappings and colors are set.
local function start(name, damage)
  local report = [[lua vim.defer_fn(function()
    local mapped = vim.fn.maparg(" fd", "n") ~= "" and vim.fn.maparg(" Gc", "n") ~= ""
    local colors = next(vim.api.nvim_get_hl(0, { name = "St_NormalMode" })) ~= nil
    io.stdout:write(("mapped=%s colors=%s"):format(mapped, colors))
    vim.cmd "qa!"
  end, 1500)]]
  local script = ([[mkdir -p "$1/nvim"
    ln -s "$XDG_DATA_HOME/nvim/lazy" "$1/nvim/lazy"
    cp -R "$XDG_DATA_HOME/nvim/base46" "$1/nvim/base46"
    cd "$1/nvim/base46"; %s; cd "$1"
    XDG_DATA_HOME="$1" nvim --headless -i NONE -c '%s' 2>/dev/null]]):format(damage, report:gsub("'", '"'))
  return T.start(script, name)
end

local cases = {
  { "whole", ":" },
  { "holds a file cut short", "head -c 900 defaults > cut; cat cut > defaults; unlink cut" },
  { "holds an empty file", ": > statusline" },
  { "holds a .DS_Store", "printf '\\0\\0\\0\\1Bud1' > .DS_Store" },
  { "is missing", "mv ../base46 ../moved" },
}

-- All of them start at once, and each test waits for its own.
local tests = {}
for i, case in ipairs(cases) do
  local child = start("cache-" .. case[1]:gsub("%W", "-"), case[2])
  tests[i] = {
    "startup sets every mapping and color when the theme cache " .. (case[1] == "whole" and "is whole" or case[1]),
    function()
      local out = child:wait().stdout
      assert(out == "mapped=true colors=true", out)
    end,
  }
end
T.run(tests)
