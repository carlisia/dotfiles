-- luacheck config for the Neovim config; the repo's pre-commit hook runs it on staged Lua.
std = "luajit"
-- Neovim configs assign fields on vim (vim.g, vim.opt), so vim is writable. Plugin
-- globals this config assigns: Snacks in lua/configs/snacks.lua, MiniFiles in
-- lua/utils/autocmds.lua.
globals = { "vim", "Snacks", "MiniFiles" }
-- Plugin globals this config only reads.
read_globals = { "MiniSessions", "Obsidian" }
-- stylua owns layout, including line width (.stylua.toml column_width).
max_line_length = false
