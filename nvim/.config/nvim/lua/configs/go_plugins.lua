local M = {}

M.govim = {
  go = "go", -- go command, can be go[default] or e.g. go1.18beta1
  test_runner = "go", -- gotestsum + run_in_floaterm builds `gotestsum test ...`; use :GoTestSum
  lsp_cfg = false,
  lsp_keymaps = false,
  dap_debug = true,
  dap_debug_gui = true,
  dap_debug_keymap = true,
  comment_placeholder = "   ",
  lsp_inlay_hints = { enable = false }, -- true turns hints on for every buffer at startup
  comment = {
    highlight = true,
  },
  run_in_floaterm = true,
  luasnip = false, -- Go snippets live in lua/lua_snippets/go.lua
  diagnostic = {
    hdlr = true,
  },
}

return M
