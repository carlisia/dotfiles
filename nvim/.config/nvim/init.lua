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

if not vim.uv.fs_stat(lazypath) then
  local repo = "https://github.com/folke/lazy.nvim.git"
  vim.fn.system { "git", "clone", "--filter=blob:none", repo, "--branch=stable", lazypath }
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

-- load themes
for _, v in ipairs(vim.fn.readdir(vim.g.base46_cache)) do
  dofile(vim.g.base46_cache .. v)
end

require "options"
require "utils.autocmds"
require "nvchad.autocmds"

-- Wrap mappings in case there are plugin-dependent or async features
vim.schedule(function()
  require "mappings"
end)
