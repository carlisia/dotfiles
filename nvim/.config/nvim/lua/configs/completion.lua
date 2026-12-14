local M = {}

local cmp = require "cmp"

-- Orders two LuaSnip entries by snippet priority, so snippets loaded from this config
-- (override_priority = 2000 in options.lua) list above plugin snippets. Returns nil
-- for any pair that is not two snippets, deferring to the next comparator.
local function snippet_priority(e1, e2)
  local d1, d2 = e1.completion_item.data, e2.completion_item.data
  if not (type(d1) == "table" and d1.snip_id and type(d2) == "table" and d2.snip_id) then
    return nil
  end
  local ls = require "luasnip"
  local p1 = (ls.get_id_snippet(d1.snip_id) or {}).effective_priority or 1000
  local p2 = (ls.get_id_snippet(d2.snip_id) or {}).effective_priority or 1000
  if p1 ~= p2 then
    return p1 > p2
  end
  return nil
end

M.config = function()
  -- nvim-cmp starts completion only when the cursor advances one column, so deleting
  -- characters neither opens the menu nor refreshes an open one, whose items were
  -- fetched for the longer word. Complete again whenever a change shortens the current
  -- line and leaves a keyword character or a "." before the cursor. Comparing lengths, not
  -- cursor columns, keeps cursor motion without an edit from counting as a deletion.
  -- The length is recorded on entering insert mode and on moving to another line, so
  -- a deletion that is the first edit there is still compared against the line.
  local group = vim.api.nvim_create_augroup("cmp_complete_on_delete", { clear = true })
  local last = { buf = -1, row = -1, len = 0 }
  local function remember(buf)
    last = { buf = buf, row = vim.api.nvim_win_get_cursor(0)[1], len = #vim.api.nvim_get_current_line() }
  end

  vim.api.nvim_create_autocmd("InsertEnter", {
    group = group,
    callback = function(args)
      remember(args.buf)
    end,
  })
  vim.api.nvim_create_autocmd("CursorMovedI", {
    group = group,
    callback = function(args)
      if args.buf ~= last.buf or vim.api.nvim_win_get_cursor(0)[1] ~= last.row then
        remember(args.buf)
      end
    end,
  })
  vim.api.nvim_create_autocmd("TextChangedI", {
    group = group,
    callback = function(args)
      local cursor = vim.api.nvim_win_get_cursor(0)
      local row, col = cursor[1], cursor[2]
      local line = vim.api.nvim_get_current_line()
      local deleted = args.buf == last.buf and row == last.row and #line < last.len
      remember(args.buf)
      if not deleted or not M.disable_cmp() then
        return
      end
      if line:sub(1, col):match "[%w_.]$" then
        cmp.complete()
      end
    end,
  })

  -- Setup vim-dadbod
  cmp.setup.filetype({ "sql", "mysql", "plsql" }, {
    sources = {
      { name = "vim-dadbod-completion" },
      { name = "buffer" },
    },
  })

  -- `/` cmdline setup.
  cmp.setup.cmdline("/", {
    completion = { completeopt = "menu,menuone,noselect" },
    formatting = {
      format = function(_, vim_item)
        vim_item.kind = "" -- remove kind text
        return vim_item
      end,
    },

    mapping = cmp.mapping.preset.cmdline(),
    sources = {
      { name = "buffer" },
    },
  })

  -- `:` cmdline setup.
  cmp.setup.cmdline(":", {
    completion = { completeopt = "menu,menuone,noselect" },
    formatting = {
      format = function(_, vim_item)
        vim_item.kind = "" -- remove kind text
        -- vim_item.menu = "" -- remove menu
        return vim_item
      end,
    },

    mapping = cmp.mapping.preset.cmdline(),
    sources = cmp.config.sources({
      { name = "path" },
    }, {
      {
        name = "cmdline",
        option = {
          ignore_cmds = { "Man", "!" },
        },
      },
    }),
  })
end

-- Function to determine when completion should be enabled
function M.disable_cmp()
  local context = require "cmp.config.context"
  local api = vim.api
  local fn = vim.fn

  -- Allow completion in command mode
  if api.nvim_get_mode().mode == "c" then
    return true
  end

  -- Disable in prompt buffers
  if api.nvim_get_option_value("buftype", { buf = 0 }) == "prompt" then
    return false
  end

  -- Disable while recording/executing macros
  if fn.reg_recording() ~= "" or fn.reg_executing() ~= "" then
    return false
  end

  -- Disable completion inside comments
  if context.in_treesitter_capture "comment" or context.in_syntax_group "Comment" then
    return false
  end

  return true
end

M.cmp = {
  completion = { completeopt = "menu,menuone" },

  -- Select the first item in sort order, not the one the language server flags.
  preselect = cmp.PreselectMode.None,

  view = {
    entries = "custom", -- can be "custom", "wildmenu" or "native"
  },

  -- Control completion activation
  enabled = M.disable_cmp,

  sources = cmp.config.sources {
    {
      name = "nvim_lsp",
      group_index = 1,
      entry_filter = function(entry, _)
        local context = require "cmp.config.context"
        local kind = require("cmp.types").lsp.CompletionItemKind[entry:get_kind()]

        -- Exclude all completions inside comments
        if context.in_treesitter_capture "comment" or context.in_syntax_group "Comment" then
          return false
        end

        -- Exclude "Text" completions globally
        if kind == "Text" then
          return false
        end

        return true
      end,
    },
    { name = "nvim_lua", group_index = 2 },
    {
      name = "luasnip",
      group_index = 3,
      entry_filter = function(_, _)
        -- Prevent all snippet completions inside comments
        local context = require "cmp.config.context"
        return not (context.in_treesitter_capture "comment" or context.in_syntax_group "Comment")
      end,
    },
    { name = "path", keyword_length = 3, group_index = 2 },
    { name = "render-markdown" },
  },
  { name = "buffer", keyword_length = 4 },

  sorting = {
    priority_weight = 2,
    comparators = {
      snippet_priority,
      cmp.config.compare.offset,
      cmp.config.compare.exact,
      cmp.config.compare.score,
      cmp.config.compare.locality,
      cmp.config.compare.kind,
      cmp.config.compare.length,
      cmp.config.compare.order,
    },
  },

  mapping = {
    ["<C-n>"] = cmp.mapping.select_next_item { behavior = cmp.SelectBehavior.Insert },
    ["<C-p>"] = cmp.mapping.select_prev_item { behavior = cmp.SelectBehavior.Insert },
    ["<C-y>"] = cmp.mapping(
      cmp.mapping.confirm {
        behavior = cmp.ConfirmBehavior.Insert,
        select = true,
      },
      { "i", "c" }
    ),
    ["<C-g>"] = function()
      if cmp.visible_docs() then
        cmp.close_docs()
      else
        cmp.open_docs()
      end
    end,
  },

  experimental = { ghost_text = true },
}

return M
