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

-- Select mode, where typing replaces a highlighted snippet placeholder, shows the
-- Insert bar. guicursor has no entry for Select and draws it with Visual's, so the
-- Visual entry is overridden for as long as Select mode lasts. \19 is Ctrl-S, the
-- mode() value of blockwise Select.
local guicursor = vim.o.guicursor
local select_cursor = vim.api.nvim_create_augroup("select_mode_cursor", { clear = true })
vim.api.nvim_create_autocmd("ModeChanged", {
  group = select_cursor,
  pattern = "*:[sS\19]*",
  callback = function()
    vim.o.guicursor = guicursor .. ",v:ver25"
  end,
})
vim.api.nvim_create_autocmd("ModeChanged", {
  group = select_cursor,
  pattern = "[sS\19]*:*",
  callback = function()
    if not vim.api.nvim_get_mode().mode:match "^[sS\19]" then
      vim.o.guicursor = guicursor
    end
  end,
})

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

-- Keep the old file until the new one is written, so a full disk or a crash during :w leaves
-- a whole copy. mini.basics turns this off, and its setup runs before this file.
option.writebackup = true

-- Undo survives when another program saves the open file, however long it is. By default a
-- file of more than 10000 lines loses its history on such a reload.
option.undoreload = -1
