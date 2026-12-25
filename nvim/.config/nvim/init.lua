vim.g.base46_cache = vim.fn.stdpath "data" .. "/base46/"
vim.g.mapleader = " "

-- Go snippets come only from lua/lua_snippets/go.lua, so friendly-snippets' go.json is
-- skipped. Set before lazy.setup(): nvim-cmp loads at startup and pulls in LuaSnip,
-- whose NvChad config reads this while loading friendly-snippets.
vim.g.vscode_snippets_exclude = { "go" }

-- Add LuaRocks path for jsregexp (needed by LuaSnip)
-- Neovim uses LuaJIT which is Lua 5.1 compatible
package.path = package.path .. ";" .. vim.fn.expand "$HOME" .. "/.luarocks/share/lua/5.1/?.lua"
package.path = package.path .. ";" .. vim.fn.expand "$HOME" .. "/.luarocks/share/lua/5.1/?/init.lua"
package.cpath = package.cpath .. ";" .. vim.fn.expand "$HOME" .. "/.luarocks/lib/lua/5.1/?.so"

-- bootstrap lazy and all plugins
local lazypath = vim.fn.stdpath "data" .. "/lazy/lazy.nvim"

if not vim.uv.fs_stat(lazypath .. "/lua/lazy/init.lua") then
  local repo = "https://github.com/folke/lazy.nvim.git"
  local out = vim.fn.system { "git", "clone", "--filter=blob:none", repo, "--branch=stable", lazypath }
  if vim.v.shell_error ~= 0 then
    error(("lazy.nvim, which loads every plugin, was not cloned to %s:\n%s"):format(lazypath, out), 0)
  end
end

vim.opt.rtp:prepend(lazypath)

local lazy_config = require "configs.lazy"

-- Must load before lazy.setup(): it fixes up `vim.t.bufs` ahead of NvChad's
-- own tabufline autocmd, and autocmds run in registration order.
require "utils.nvchad_bufs_guard"

-- load plugins
require("lazy").setup({
  {
    "NvChad/NvChad",
    lazy = false,
    branch = "v2.5",
    import = "nvchad.plugins",
  },

  { import = "plugins" },
}, lazy_config)

-- Load the compiled themes. base46 writes these files in place, so a killed compile leaves one
-- empty or cut short: compile them again when a file is missing, empty or unreadable. An
-- error here stops this file, and with it the options, autocmds and mappings below.
local function load_theme_cache()
  local dir = vim.g.base46_cache
  assert(vim.uv.fs_stat(dir .. "defaults"), "no compiled theme in " .. dir)
  for _, name in ipairs(vim.fn.readdir(dir)) do
    -- A dotfile, such as Finder's .DS_Store, is not a theme file.
    if name:sub(1, 1) ~= "." then
      assert(vim.uv.fs_stat(dir .. name).size > 0, name .. " is empty")
      dofile(dir .. name)
    end
  end
end
local cache_ok, cache_err = pcall(load_theme_cache)
if not cache_ok then
  local ok, err = pcall(function()
    require("base46").load_all_highlights()
  end)
  vim.schedule(function()
    vim.notify(
      ok and "Theme cache was damaged and has been rebuilt: " .. cache_err or "Theme cache not rebuilt: " .. err,
      ok and vim.log.levels.WARN or vim.log.levels.ERROR
    )
  end)
end

require "options"
require "utils.autocmds"
require("utils.unsaved_text").setup()
require "nvchad.autocmds"

-- Wrap mappings in case there are plugin-dependent or async features
vim.schedule(function()
  require "mappings"
end)
