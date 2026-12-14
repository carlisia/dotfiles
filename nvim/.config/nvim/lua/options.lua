require "nvchad.options"

-- How to set options from Lua:
-- Use vim.opt only for "list"/"map" like options ('listchars', 'fillchars', etc.) as it has :append() / :remove() methods,
-- and use vim.o for everything else.
-- Using vim.opt for all options is not an error, but vim.o is a more reliable interface.
local option = vim.o
local g = vim.g
local opt = vim.opt

vim.api.nvim_set_hl(0, "SnacksPickerDir", { link = "Text" })
vim.api.nvim_set_hl(0, "SnacksPickerPathHidden", { link = "Text" })
vim.api.nvim_set_hl(0, "SnacksPickerPathIgnored", { link = "Comment" })
vim.api.nvim_set_hl(0, "SnacksPickerGitStatusUntracked", { link = "Special" })

vim.opt.guicursor = "n-v-c-sm:block,i-ci-ve:ver25,r-cr-o:hor20" -- just in case

opt.termguicolors = true
option.cursorline = true
option.cursorlineopt = "both"
g.markdown_folding = 1

require("luasnip.loaders.from_vscode").lazy_load {
  paths = vim.g.vscode_snippets_path or vim.fn.stdpath "config" .. "/snippets",
  -- Ranks above plugin snippets (default 1000); see snippet_priority in configs/completion.lua.
  override_priority = 2000,
}

require("luasnip.loaders.from_lua").load {
  paths = vim.g.lua_snippets_path or vim.fn.stdpath "config" .. "/lua/lua_snippets",
  -- Ranks above plugin snippets (default 1000); see snippet_priority in configs/completion.lua.
  override_priority = 2000,
}

g.root_spec = { "cwd" }
opt.clipboard:append { "unnamed", "unnamedplus" }
