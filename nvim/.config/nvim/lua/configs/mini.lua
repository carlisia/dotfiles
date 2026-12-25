local M = {}

local vault_main = vim.env.VAULT_MAIN or ""
vault_main = vim.fs.normalize(vault_main):gsub("/$", "")

local excluded_list = require("configs.obsidian").exclude
local excluded = {}
for _, name in ipairs(excluded_list) do
  excluded[name] = true
end

local function filter_fn(entry)
  local is_in_vault = vim.startswith(entry.path, vault_main)
  if is_in_vault and excluded[entry.name] then
    return false
  end
  return true
end

M.ai = {
  mappings = {
    -- Main textobject prefixes
    around = "a",
    inside = "i",

    -- Next/last variants
    around_next = "an",
    inside_next = "in",
    around_last = "al",
    inside_last = "il",

    -- Move cursor to corresponding edge of `a` textobject
    goto_left = "g[",
    goto_right = "g]",
  },
}

M.basics = {
  options = {
    basic = true, -- 'number', 'ignorecase', ...
    extra_ui = false, -- 'winblend' (sets floating win to transparent), 'cmdheight=0', ...
    win_borders = "double", -- 'default', single', 'double', ...
  },

  mappings = {
    -- Basic mappings (better 'jk', save with Ctrl+S, ...)
    basic = true,
    -- Window navigation with <C-hjkl>, resize with <C-arrow>
    windows = true,
    -- Move cursor in Insert, Command, and Terminal mode with <M-hjkl>
    move_with_alt = true,
  },

  autocommands = {
    -- Basic autocommands (highlight on yank, start Insert in terminal, ...)
    basic = true,
    -- Set 'relativenumber' only in linewise and blockwise Visual mode
    relnum_in_visual_mode = true,
  },
}

M.comment = {
  options = {
    ignore_blank_line = true,
  },
  mappings = {
    comment = "-",
    comment_line = "-",
    comment_visual = "-",
    textobject = "-",
  },
}

local miniclue = require "mini.clue"
M.clue = {
  clues = {
    miniclue.gen_clues.builtin_completion(),
    miniclue.gen_clues.g(),
    miniclue.gen_clues.marks(),
    miniclue.gen_clues.registers(),
    miniclue.gen_clues.windows {
      submode_move = true,
      submode_navigate = true,
      submode_resize = true,
    },
    miniclue.gen_clues.z(),

    -- Submode for iterating buffers and windows with mini.bracketed:
    { mode = "n", keys = "]b", postkeys = "]" },
    { mode = "n", keys = "]w", postkeys = "]" },
    { mode = "n", keys = "[b", postkeys = "[" },
    { mode = "n", keys = "[w", postkeys = "[" },

    { mode = "n", keys = "<leader>b", desc = "Buffers..." },
    { mode = "n", keys = "<leader>g", desc = "Git..." },
    { mode = "n", keys = "<leader>G", desc = "Gitsigns..." },
    { mode = "n", keys = "<leader>f", desc = "Files..." },
    { mode = "n", keys = "<leader>l", desc = "LSP..." },
    { mode = "n", keys = "<leader>L", desc = "Leet..." },
    { mode = "n", keys = "<leader>n", desc = "Notifications..." },
    { mode = "n", keys = "<leader>p", desc = "Proj/Todos..." },
    { mode = "n", keys = "<leader>s", desc = "Snacks..." },
    { mode = "n", keys = "<leader>w", desc = "Dashboards..." },
    { mode = "n", keys = "<leader>-", desc = "Sessions..." },

    -- These are language dependent - adding here for namespacing
    -- Go
    { mode = "n", keys = "<leader>lj", desc = "Struct tags/JSON..." },
    { mode = "n", keys = "<leader>d", desc = "-- Code debug..." },
    { mode = "n", keys = "<leader>m", desc = "-- Go mod..." },
    { mode = "n", keys = "<leader>r", desc = "-- Code run..." },
    { mode = "n", keys = "<leader>t", desc = "-- Code test..." },
    { mode = "n", keys = "<leader>tv", desc = "Verbose..." },
    { mode = "n", keys = "<leader>u", desc = "-- Code utils..." },
    -- Images/markdown
    { mode = "n", keys = "<leader>o", desc = "-- Obsidian..." },
    { mode = "n", keys = "<leader>oa", desc = "Actions..." },
    { mode = "x", keys = "<leader>o", desc = "-- Obsidian..." },
    { mode = "x", keys = "<leader>oa", desc = "Actions..." },
    { mode = "x", keys = "<leader>ol", desc = "Links..." },
    { mode = "n", keys = "<leader>od", desc = "Dailies..." },
    { mode = "n", keys = "<leader>ol", desc = "Links..." },
    { mode = "n", keys = "<leader>ot", desc = "Templates..." },

    { mode = "n", keys = "<leader>i", desc = "-- Images..." },
  },
  triggers = {
    -- Built-in completion
    { mode = "i", keys = "<C-x>" }, -- INSERT ONLY

    -- `g` key
    { mode = "n", keys = "g" },
    { mode = "x", keys = "g" },

    -- Marks
    { mode = "n", keys = "'" },
    { mode = "n", keys = "`" },
    { mode = "x", keys = "'" },
    { mode = "x", keys = "`" },

    -- Registers
    { mode = "n", keys = '"' },
    { mode = "x", keys = '"' },
    { mode = "i", keys = "<C-r>" },
    { mode = "c", keys = "<C-r>" },

    -- Window commands
    { mode = "n", keys = "<C-w>" },

    -- `z` key'
    { mode = "n", keys = "z" },
    { mode = "x", keys = "z" },

    -- Extra
    { mode = "n", keys = [[\]] }, -- mini.basics
    { mode = "n", keys = "<leader>" }, -- mini.basics
    { mode = "n", keys = "[" }, -- mini.bracketed
    { mode = "n", keys = "]" },
    { mode = "x", keys = "[" },
    { mode = "x", keys = "]" },

    -- select, swap, mov, repeat
  },
  window = {
    delay = 100,
    config = {
      border = "double",
    },
  },
}

vim.cmd [[
hi! MiniHipatternsCustDone guifg=#000000 guibg=#00CC00 gui=bold
hi! MiniHipatternsCustNote guifg=#FF4000 guibg=#FFFF00 gui=bold
]]
M.hipatterns = {
  highlighters = {
    done = { pattern = "%f[%w]()DONE()%f[%W]", group = "MiniHipatternsCustDone" },
    fixing = { pattern = "%f[%w]()fixing()%f[%W]", group = "MiniHipatternsFixme" },
    hacking = { pattern = "%f[%w]()hacking()%f[%W]", group = "MiniHipatternsHack" },
    noting = { pattern = "%f[%w]()noting()%f[%W]", group = "MiniHipatternsCustNote" },
  },
}

M.files = {
  options = {
    -- Whether to delete permanently or move into module-specific trash
    -- To get this dir run :echo stdpath('data')
    -- ~/.local/share/neobean/mini.files/trash
    permanent_delete = false,
  },
  windows = {
    preview = false,
    width_focus = 30,
    width_preview = 80,
  },
  mappings = {
    go_in_plus = "<Tab>",
    close = "<Esc>",
  },

  content = {
    filter = filter_fn,
  },
}

local jump2d = require "mini.jump2d"

-- Two spots per line between its first and last non-blank characters: the starts of
-- the words nearest 1/3 and 2/3 of the way across. A word is a run of characters that
-- are neither space nor punctuation, so `v1.value` holds two. Positions are bytes, so
-- a line with tabs or multibyte text spreads by bytes, not by screen columns.
local function thirds_spotter(line_num)
  local line = vim.fn.getline(line_num)
  local first, last = line:find "%S", line:find "%S%s*$"
  if not first then
    return {}
  end
  local starts = {}
  for s in line:gmatch "()[^%s%p]+" do
    table.insert(starts, s)
  end
  local res = {}
  for _, frac in ipairs { 1 / 3, 2 / 3 } do
    local target, best = first + (last - first) * frac, nil
    for _, s in ipairs(starts) do
      if not best or math.abs(s - target) < math.abs(best - target) then
        best = s
      end
    end
    table.insert(res, best)
  end
  return res
end

-- Up to four spots per line: its first and last non-blank characters, and the word
-- starts nearest 1/3 and 2/3 across. union() drops duplicates, so a line of few
-- words gets fewer spots, a one-character line gets one, and a blank line one.
M.jump2d = {
  spotter = jump2d.gen_spotter.union(
    jump2d.gen_spotter.pattern("^%s*%S", "end"),
    thirds_spotter,
    jump2d.gen_spotter.pattern("%S%s*$", "start")
  ),
  silent = true,
}

local minimap = require "mini.map"

-- Custom integration: show staged git changes on the minimap.
-- The built-in gitsigns integration only shows unstaged hunks.
-- This reads hunks_staged from gitsigns' cache to fill the gap.
-- Only active when gitsigns signs_staged_enable = true, since
-- that's the setting that tells gitsigns to compute staged hunks.
local function gitsigns_staged_integration()
  local hl_groups = {
    add = "GitSignsStagedAdd",
    change = "GitSignsStagedChange",
    delete = "GitSignsStagedDelete",
  }

  local augroup = vim.api.nvim_create_augroup("MiniMapGitsignsStaged", {})
  vim.api.nvim_create_autocmd("User", {
    group = augroup,
    pattern = "GitSignsUpdate",
    callback = function()
      pcall(require("mini.map").refresh, {}, { lines = false, scrollbar = false })
    end,
    desc = "Refresh mini.map on GitSignsUpdate (staged)",
  })

  return function()
    -- Check at refresh time so gitsigns is guaranteed to be loaded.
    local cfg_ok, gs_config = pcall(require, "gitsigns.config")
    if not cfg_ok or not gs_config or not gs_config.config.signs_staged_enable then
      return {}
    end

    local ok, gs_cache = pcall(require, "gitsigns.cache")
    if not ok or gs_cache == nil then
      return {}
    end

    local buf = require("mini.map").current.buf_data.source
    local bcache = gs_cache.cache[buf]
    if bcache == nil or bcache.hunks_staged == nil then
      return {}
    end

    local result = {}
    for _, h in ipairs(bcache.hunks_staged) do
      local hl = hl_groups[h.type] or hl_groups.change
      local start = h.added.start
      local count = math.max(h.added.count, 1)
      for line = start, start + count - 1 do
        table.insert(result, { line = line, hl_group = hl })
      end
    end
    return result
  end
end

-- Custom integration: show committed-history changes (HEAD~N vs HEAD) on the
-- minimap, in the muted GitSignsCommitted* colors. The overlay itself is
-- computed in utils/git_committed.lua, which also refreshes the map when its
-- async recompute lands; this integration just reads the cached result.
local function gitsigns_committed_integration()
  return function()
    local ok, gc = pcall(require, "utils.git_committed")
    if not ok then
      return {}
    end
    local buf = require("mini.map").current.buf_data.source
    if not buf then
      return {}
    end
    return gc.committed_lines(buf)
  end
end

M.map = {
  integrations = {
    minimap.gen_integration.gitsigns(),
    gitsigns_staged_integration(),
    gitsigns_committed_integration(),
    minimap.gen_integration.diagnostic(),
    minimap.gen_integration.builtin_search(),
  },
  symbols = {
    encode = minimap.gen_encode_symbols.dot "4x2",
  },
  window = {
    width = 10,
    winblend = 25,
    show_integration_count = false,
  },
}

M.sessions = {
  hooks = {
    pre = {
      -- Another session is about to take the place of this layout.
      read = function(session)
        require("utils.folder_session").write(session.path)
      end,
      write = function()
        for _, win in ipairs(vim.api.nvim_list_wins()) do
          local buf = vim.api.nvim_win_get_buf(win)
          if vim.bo[buf].filetype == "Outline" then
            pcall(vim.api.nvim_win_close, win, true)
          end
        end
      end,
    },
    post = {
      read = function(session)
        require("utils.folder_session").opened(session.path)
        -- Wait until everything's restored before cleaning up
        vim.schedule(function()
          for _, win in ipairs(vim.api.nvim_list_wins()) do
            local buf = vim.api.nvim_win_get_buf(win)
            local name = vim.api.nvim_buf_get_name(buf)
            local bt = vim.bo[buf].buftype

            if name == "" and bt == "" then
              pcall(vim.api.nvim_win_close, win, true)
            end
          end
        end)
      end,
    },
  },
}

return M
