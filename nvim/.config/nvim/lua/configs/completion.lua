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

-- Lists LuaSnip entries above those of every other source. Returns nil when both or
-- neither are snippets, deferring to the next comparator.
local function snippets_first(e1, e2)
  local s1, s2 = e1.source.name == "luasnip", e2.source.name == "luasnip"
  if s1 ~= s2 then
    return s1
  end
  return nil
end

-- Puts a snippet's description in a code fence in the documentation popup. The popup is
-- Markdown, which reads the [string] of map[string]int as a link and hides its brackets.
-- cmp_luasnip writes a header, a --- rule, the description, then the code in a fence.
local function fence_snippet_descriptions()
  local source = require "cmp_luasnip"
  local resolve = source.resolve
  function source:resolve(item, callback)
    resolve(self, item, function(resolved)
      local doc = resolved.documentation
      doc.value = doc.value:gsub("\n%-%-%-\n(.-)\n+```", "\n---\n```\n%1\n```\n\n```", 1)
      callback(resolved)
    end)
  end
end

M.config = function()
  fence_snippet_descriptions()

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

  -- Whether the cursor follows a keyword character or a ".".
  local function after_word()
    return vim.api.nvim_get_current_line():sub(1, vim.api.nvim_win_get_cursor(0)[2]):match "[%w_.]$" ~= nil
  end

  -- With no word before the cursor, an open menu would list every item. Resetting drops the
  -- items too, so that a pending refresh cannot open it again.
  local function close_menu()
    cmp.core:reset()
    cmp.core.view:close()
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
      elseif #vim.api.nvim_get_current_line() == last.len and cmp.visible() and not after_word() then
        close_menu() -- the cursor moved without an edit
      end
    end,
  })
  vim.api.nvim_create_autocmd("TextChangedI", {
    group = group,
    callback = function(args)
      local row = vim.api.nvim_win_get_cursor(0)[1]
      local line = vim.api.nvim_get_current_line()
      local deleted = args.buf == last.buf and row == last.row and #line < last.len
      remember(args.buf)
      if not deleted or not M.disable_cmp() then
        return
      end
      if after_word() then
        cmp.complete()
      else
        close_menu()
      end
    end,
  })

  -- nvim-cmp compares the cursor with where it was at the last edit, so it passes over the
  -- first character typed at a new place. Report each typed character to it; it ignores a
  -- change it has already seen. Several characters at once are an accepted entry or a
  -- mapping, which should not open the menu.
  local typed = 0
  vim.api.nvim_create_autocmd("InsertCharPre", {
    group = group,
    callback = function()
      typed = typed + 1
    end,
  })
  vim.api.nvim_create_autocmd("TextChangedI", {
    group = group,
    callback = function()
      local one = typed == 1
      typed = 0
      if one and M.disable_cmp() then
        cmp.core:on_change "TextChanged"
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
  -- noselect opens the menu with nothing selected, so <CR> is a plain newline until
  -- <Tab> or <C-n> picks an entry.
  completion = { completeopt = "menu,menuone,noselect" },

  -- Ignore the item the language server flags for preselection.
  preselect = cmp.PreselectMode.None,

  view = {
    entries = "custom", -- can be "custom", "wildmenu" or "native"
  },

  -- Control completion activation
  enabled = M.disable_cmp,

  -- The second group is asked only when the first has nothing.
  sources = cmp.config.sources({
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
  }, {
    { name = "buffer", keyword_length = 4 },
  }),

  sorting = {
    priority_weight = 2,
    comparators = {
      -- Ranks above snippets_first because <C-y> accepts the top entry when none is
      -- selected: a fully typed word such as err stays itself, not errif.
      cmp.config.compare.exact,
      snippets_first,
      snippet_priority,
      cmp.config.compare.offset,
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
    ["<CR>"] = cmp.mapping.confirm {
      behavior = cmp.ConfirmBehavior.Insert,
      select = false,
    },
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
