Snacks = Snacks

local M = {}

-- Double-click tracker for the explorer. This terminal never delivers
-- <2-LeftMouse>: Neovim only synthesizes that when two presses land within
-- 'mousetime' (500ms), and measured clicks here arrive ~700ms apart, so snacks'
-- own <2-LeftMouse> -> confirm mapping never fires. That leaves <LeftRelease>
-- as the only usable signal, and the gap between two of them was never below
-- 648ms in a 15 click sample, so a 400ms window never matched either and
-- double clicking did nothing at all, silently.
--
-- The window is therefore wide enough to cover the observed gaps. To keep a
-- window that wide from turning two unrelated single clicks into a confirm,
-- both clicks must also land on the same row of the same window; clicking the
-- same entry twice is unambiguous intent no matter how slow the second click.
local DOUBLE_CLICK_MS = 1000
local last_click = { time = 0, row = -1, win = -1 }

local vault_main = vim.env.VAULT_MAIN or ""
vault_main = vim.fs.normalize(vault_main):gsub("/$", "")
local gh_projects = vim.env.PROJECTS or ""
gh_projects = vim.fs.normalize(gh_projects):gsub("/$", "")

local excluded = require("configs.obsidian").exclude
local key_search = require "utils.key_search"
local text_search = require "utils.text_search"

-- Homebrew's mmdc, which snacks.image runs to render mermaid blocks, ships without a
-- browser and fails to find one on its own; point its puppeteer at the installed Chrome.
local chrome = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
if not vim.env.PUPPETEER_EXECUTABLE_PATH and vim.uv.fs_stat(chrome) then
  vim.env.PUPPETEER_EXECUTABLE_PATH = chrome
end

-- Rex draws images the way Ghostty does, but snacks.image does not know Rex by name and
-- leaves images blank there; SNACKS_GHOSTTY makes it treat the terminal as Ghostty.
if vim.env.TERM_PROGRAM == "rex" and not vim.env.SNACKS_GHOSTTY then
  vim.env.SNACKS_GHOSTTY = "1"
end

-- snacks.image keeps a deleted buffer's inline renderer autocmds. :bdelete keeps the
-- buffer number, so on reopen that renderer's BufWinEnter draws every image again beside
-- the new renderer's, and each image shows twice. Drop the autocmds with the buffer.
vim.api.nvim_create_autocmd("BufDelete", {
  group = vim.api.nvim_create_augroup("snacks_image_inline_cleanup", { clear = true }),
  callback = function(ev)
    pcall(vim.api.nvim_del_augroup_by_name, "snacks.image.inline." .. ev.buf)
  end,
})

-- Columns the explorer sidebar opens at. A resize while it is open lasts until it
-- closes; every open starts again at this width.
local EXPLORER_WIDTH = 25

-- In the commit lists of a file and of a line, Enter shows the commit and <C-r> puts the
-- file back to it, after a question. The picker's own Enter checks the old version out
-- over the file and stages it, without asking.
local commit_list = {
  confirm = function(picker, item)
    picker:close()
    if item then
      require("utils.git_commit").show(item)
    end
  end,
  actions = {
    git_restore_from = function(picker, item)
      if item then
        require("utils.git_commit").restore(picker, item)
      end
    end,
  },
  win = { input = { keys = { ["<c-r>"] = { "git_restore_from", mode = { "n", "i" }, nowait = true } } } },
}

-- Opens a changed file at its first changed line, or a hunk at its own.
local function open_at_change(picker, item, action)
  if item then
    local diff = item.diff
    if not diff then
      local cmd = { "git", "diff", "HEAD", "--no-color", "--no-ext-diff", "--", item.file }
      diff = vim.system(cmd, { cwd = item.cwd, text = true }):wait().stdout
    end
    local first, body = (diff or ""):match "@@ %-%S+ %+(%d+)[^\n]*\n(.*)"
    if first then
      -- A hunk starts with unchanged lines, which begin with a space.
      local line = tonumber(first)
      for text in vim.gsplit(body, "\n") do
        if text:sub(1, 1) ~= " " then
          break
        end
        line = line + 1
      end
      item.pos = { math.max(line, 1), 0 }
    end
  end
  Snacks.picker.actions.jump(picker, item, action)
end

-- Opens the chosen file, at the line typed after its name ("cart.go:4") also when the file is
-- open already. With no file the picker stays, with what was typed.
local function open_named(picker, item, action)
  if not item then
    vim.notify("Nothing found", vim.log.levels.WARN)
    return
  end
  local typed = picker.matcher.file
  if typed then
    item.pos = typed.pos
  end
  Snacks.picker.actions.jump(picker, item, action)
end

local root_patterns = {
  ".git",
  "go.mod",
  "package.json",
  ".obsidian",
  "init.lua",
  "package.json",
  "Makefile",
}
vim.g.root_spec = { root_patterns, "lsp", "cwd" }

-- HACK: https://github.com/folke/snacks.nvim/discussions/1581
-- check later if better solution appears to filter
-- out excluded directories & files inside excluded directories:
local function filter_fn(item)
  for part in vim.gsplit(item.file or "", "/", { plain = true }) do
    if vim.list_contains(excluded, part) then
      return false
    end
  end
  return true
end

-- Order names the way `eza` and `ls -a` list them: one case-insensitive natural sort
-- (file2 before file10), directories and files mixed, so dot-entries lead because "."
-- sorts before letters. Names equal but for case fall back to byte order.
local function name_less(a, b)
  local al, bl = a:lower(), b:lower()
  local i, j = 1, 1
  while i <= #al and j <= #bl do
    local an, bn = al:match("^%d+", i), bl:match("^%d+", j)
    if an and bn then
      local av, bv = tonumber(an), tonumber(bn)
      if av ~= bv then
        return av < bv
      end
      i, j = i + #an, j + #bn
    else
      local ac, bc = al:sub(i, i), bl:sub(j, j)
      if ac ~= bc then
        return ac < bc
      end
      i, j = i + 1, j + 1
    end
  end
  if #al - i ~= #bl - j then
    return #al - i < #bl - j
  end
  return a < b
end

-- Whether the dashboard has room for its two columns side by side.
local function is_wide(dashboard)
  local opts = dashboard.opts
  return dashboard:size().width >= 2 * opts.width + opts.pane_gap
end

-- A picture at the top of the right column. A narrow window has one column, which is too tall
-- for the screen with the pictures in it.
local function picture(name, padding)
  return function(dashboard)
    if is_wide(dashboard) then
      return {
        pane = 2,
        section = "terminal",
        -- See:
        -- [Derek Taylor / Shell Color Scripts · GitLab](https://gitlab.com/dwt1/shell-color-scripts)
        cmd = "colorscript -e " .. name,
        height = 5,
        padding = padding,
      }
    end
  end
end

M.opts = {
  dashboard = {
    enabled = true,
    pane_gap = 20,
    preset = {
      -- Defaults to a picker that supports `fzf-lua`, `telescope.nvim` and `mini.pick`
      pick = nil,
      -- Used by the `keys` section to show keymaps.
      -- Set your custom keymaps here.
      -- When using a function, the `items` argument are the default keymaps.
      keys = {
        { icon = " ", key = "f", desc = "Find File", action = ":lua Snacks.dashboard.pick('files')" },
        { icon = " ", key = "n", desc = "New File", action = ":ene | startinsert" },
        { icon = " ", key = "g", desc = "Find Text", action = ":lua Snacks.dashboard.pick('live_grep')" },
        { icon = " ", key = "r", desc = "Recent Files", action = ":lua Snacks.dashboard.pick('oldfiles')" },
        {
          icon = " ",
          key = "c",
          desc = "Config",
          action = ":lua Snacks.dashboard.pick('files', {cwd = vim.fn.stdpath('config')})",
        },
        {
          icon = " ",
          key = "S",
          desc = "Restore Last Session",
          action = ":lua require('utils.folder_session').last()",
        },
        {
          icon = " ",
          key = "s",
          desc = "Select a Session",
          action = ":lua require('utils.session_keys').select()",
        },
        { icon = "󰒲 ", key = "L", desc = "Lazy", action = ":Lazy", enabled = package.loaded.lazy ~= nil },
        { icon = " ", key = "q", desc = "Quit", action = ":qa" },
      },
      -- Used by the `header` section
      header = [[
   ´.-::::::-.´
  .:-::::::::::::::-:.
  ´_:::    ::    :::_´
   .:( ^   :: ^   ):.
   ´:::   (..)   :::.
   ´:::::::UU:::::::´
   .::::::::::::::::.
   O::::::::::::::::O
   -::::::::::::::::-
   ´::::::::::::::::´
    .::::::::::::::.
    oO:::::::Oo
]],
    },
    sections = {
      { section = "header" },

      picture("square", 0),
      picture("crunch", 4),

      function(dashboard)
        return { section = "keys", gap = is_wide(dashboard) and 1 or 0, padding = 1 }
      end,

      -- Files under the folder Neovim is in, then the recent files not listed there.
      function()
        local recent = Snacks.dashboard.sections.recent_files
        local here = recent { cwd = true }()
        local listed = {}
        for _, item in ipairs(here) do
          listed[item.file] = true
        end
        local rest = recent {
          filter = function(file)
            return not listed[file]
          end,
        }()
        if #here == 0 then
          here = { { desc = "None in this folder yet" } }
        end
        local look = { pane = 2, icon = " ", indent = 2, padding = 1 }
        return {
          vim.tbl_extend("error", here, look, { title = "Recent Files Here" }),
          vim.tbl_extend("error", rest, look, { title = "Recent Files" }),
        }
      end,
      {
        pane = 2,
        icon = "🪐 ",
        title = "Leet",
        -- section = "",
        indent = 2,
        padding = 1,
        key = "l",
        action = ":Leet",
      },
      -- Built anew at each draw: a section table with a title loses its action after the first.
      function()
        local projects = Snacks.dashboard.sections.projects {
          action = function(folder)
            require("utils.folder_session").open(folder)
          end,
        }
        return vim.tbl_extend("error", projects, {
          pane = 2,
          icon = " ",
          title = "Projects",
          indent = 2,
          padding = 1,
        })
      end,
      {
        pane = 2,
        icon = " ",
        title = "Git Status",
        section = "terminal",
        enabled = function()
          return Snacks.git.get_root() ~= nil
        end,
        cmd = "git status --short --branch --renames",
        height = 5,
        padding = 1,
        -- Seconds. The last result shows while git runs again; with 0 it would never be saved.
        ttl = 1,
        indent = 3,
      },

      { section = "startup" },
    },
  },

  toggle = { enabled = true },
  scroll = { enabled = true }, -- handles scrolloff and mouse scrolling
  indent = { enabled = true, chunk = { enabled = true, only_current = true } },

  -- bigfile adds a new filetype bigfile to Neovim that triggers when the file is larger than the configured size
  -- This automatically prevents things like LSP and Treesitter attaching to the buffer:
  bigfile = { enabled = true },
  image = {
    enabled = true,
    force = true, -- try displaying the image, even if the terminal does not support it
    img_dirs = { "img", "images", "assets", "static", "public", "media", "attachments" },
    -- Report a failed conversion, such as mmdc rendering a mermaid block, instead of
    -- leaving the block unrendered without a word.
    convert = { notify = true },
  },
  input = { enabled = true },
  notifier = {
    enabled = true,
    top_down = false, -- place notifications from top to bottom
    -- Hide the LSP file watcher's ENOENT notice: a server asked to watch a path that
    -- does not exist, and nothing is wrong. It still lands in the notifier history.
    filter = function(notif)
      return not (notif.msg or ""):find "^watch%.watch[a-z]*: ENOENT"
    end,
  },
  -- Show the whole of a long notification; the end is often the part that says what to do.
  styles = {
    notification = { wo = { wrap = true } },
    -- The folds and their column are those of the file that was in the window.
    dashboard = { wo = { foldcolumn = "0", foldenable = false } },
  },
  quickfile = {
    enabled = true,
    -- any treesitter langs to exclude:
    exclude = { "latex" },
  },
  scope = { enabled = true },
  words = { enabled = false }, -- auto-show LSP references and quickly navigate between them
  git = { enabled = true },
  gitbrowse = { enabled = true },
  explorer = {
    enabled = true,
    replace_netrw = true,
  },
  picker = {
    enabled = true,
    filter = { filter = filter_fn, cwd = true }, -- applies to smart pickers (buffers/recent/files)
    ignored = true,
    hidden = true,
    debug = { scores = false }, -- show scores in the list
    matcher = {
      cwd_bonus = true,
      frecency = true,
    },
    -- default config for all sources:
    -- https://github.com/folke/snacks.nvim/blob/main/lua/snacks/picker/config/sources.lua
    sources = {
      -- files and buffers explicitly set ignored and hidden (to false)
      files = {
        ignored = true,
        hidden = true,
        exclude = excluded,
      },
      grep_buffers = { ignored = true, hidden = true, finder = text_search.finder },
      smart = { confirm = open_named },
      keymaps = {
        finder = key_search.finder,
        transform = key_search.transform,
        format = key_search.format,
        matcher = key_search.matcher,
        filter = { transform = key_search.as_listed },
        confirm = key_search.press,
      },
      buffers = { filter = { cwd = false } }, -- every open file, as in the bar
      git_log_file = commit_list,
      git_log_line = commit_list,
      git_status = { confirm = open_at_change },
      git_diff = { confirm = open_at_change },
      -- With nothing found, Enter keeps these open too, with what was typed.
      diagnostics = { confirm = open_named },
      lsp_implementations = { confirm = open_named },
      lsp_references = { confirm = open_named },
      lsp_symbols = { confirm = open_named },
      lsp_type_definitions = { confirm = open_named },
      lsp_workspace_symbols = { confirm = open_named },
      git_stash = {
        confirm = function(picker, item)
          picker:close()
          Snacks.picker.actions.git_stash_apply(picker, item)
        end,
      },
      grep = vim.tbl_extend("error", {
        finder = text_search.finder,
        exclude = excluded,
        ignored = false, -- Alt-i adds the files that git ignores
        confirm = text_search.open,
      }, text_search.in_order),
      grep_word = vim.tbl_extend("error", {
        exclude = excluded,
        ignored = false, -- Alt-i adds the files that git ignores
        confirm = text_search.open,
      }, text_search.in_order),
      todo_comments = vim.tbl_extend("error", {
        exclude = excluded,
        ignored = false, -- Alt-i adds the files that git ignores
        confirm = text_search.open_todo,
      }, text_search.in_order),
      explorer = {
        debug = { scores = false }, -- show scores in the list
        layout = {
          preset = "sidebar",
          cycle = false,
          layout = { width = EXPLORER_WIDTH, min_width = EXPLORER_WIDTH },
        },
        exclude = excluded,
        ---
        actions = {
          safe_delete = function(picker)
            local selected = picker:selected { fallback = true }
            local has_root = vim.iter(selected):any(function(s)
              return not s.parent
            end)
            if has_root then
              vim.print "This is root! 🧨"
              return
            end
            picker:action "explorer_del"
          end,
          double_click_confirm = function(picker)
            local now = vim.uv.hrtime() / 1e6
            local win = vim.api.nvim_get_current_win()
            local ok, cursor = pcall(vim.api.nvim_win_get_cursor, win)
            local row = ok and cursor[1] or -1

            if row == last_click.row and win == last_click.win and (now - last_click.time) < DOUBLE_CLICK_MS then
              last_click = { time = 0, row = -1, win = -1 }
              picker:action "confirm"
            else
              last_click = { time = now, row = row, win = win }
            end
          end,
        },
        win = {
          list = {
            keys = {
              ["d"] = "safe_delete",
              ["<LeftRelease>"] = "double_click_confirm",
            },
          },
        },
      },
      projects = {
        -- https://github.com/folke/snacks.nvim/blob/main/docs/picker.md#projects
        recent = true,
        matcher = {
          frecency = true, -- use frecency boosting
          sort_empty = true, -- sort even when the filter is empty
          cwd_bonus = true,
        },
        filter = { cwd = false }, -- the other projects are the ones to go to
        dev = { "~/.config/", "~/code/src/github.com/" },
        max_depth = 3, -- owner/repo/.git
        projects = {
          vault_main,
          gh_projects,
          gh_projects .. "/exploring",
          gh_projects .. "/learning",
          gh_projects .. "/collaborating",
          gh_projects .. "/contributing",
          gh_projects .. "/carlisia/dotfiles",
          "~/.config/nvim",
          "~/Documents/01-Projects/",
          "~/Documents/01-Projects/Learning",
          "~/Documents/02-Areas/",
          "~/Documents/03-Resources/",
          "~/Documents/04-Archive/",
        },
        patterns = root_patterns,
        confirm = function(picker, item)
          picker:close()
          if item then
            require("utils.folder_session").open(item.file)
          end
        end,
      },
    },
    ui_select = true, -- replace `vim.ui.select` with /the snacks picker
    indent = { chunk = { enabled = true } },
    layout = {
      preset = "ivy",
      cycle = false,
      position = "bottom",
    },
    layouts = {
      -- Got example from here:
      -- https://github.com/folke/snacks.nvim/discussions/468
      ivy = {
        layout = {
          box = "vertical",
          backdrop = false,
          row = -1,
          width = 0,
          height = 0.3,
          border = "top",
          title = " {title} {live} {flags}",
          title_pos = "left",
          { win = "input", height = 1, border = "bottom" },
          {
            box = "horizontal",
            { win = "list", border = "none" },
            { win = "preview", title = "{preview}", width = 0.5, border = "left" },
          },
        },
      },
      -- To modify the layout width:
      vertical = {
        layout = {
          backdrop = false,
          width = 0.8,
          min_width = 80,
          height = 0.8,
          min_height = 30,
          box = "vertical",
          border = "rounded",
          title = "{title} {live} {flags}",
          title_pos = "center",
          { win = "input", height = 1, border = "bottom" },
          { win = "list", border = "none" },
          { win = "preview", title = "{preview}", height = 0.4, border = "top" },
        },
      },
    },
    win = {
      input = {
        keys = {
          -- To close the picker on ESC instead of going to normal mode:
          ["<Esc>"] = { "close", mode = { "n", "i" } },
          -- Scroll the preview with Shift and an arrow: a letter here, such as J, could not
          -- be typed into the search.
          ["<S-Down>"] = { "preview_scroll_down", mode = { "i", "n" } },
          ["<S-Up>"] = { "preview_scroll_up", mode = { "i", "n" } },
          ["<S-Left>"] = { "preview_scroll_left", mode = { "i", "n" } },
          ["<S-Right>"] = { "preview_scroll_right", mode = { "i", "n" } },

          ["<c-h>"] = { "edit_split", mode = { "i", "n" } },
          -- Left to Neovim, which clears what was typed. Ctrl-d and the arrows move the list.
          ["<c-u>"] = false,
        },
      },
    },
  },
}
M.keys = {
  ------- Main
  {
    "\\d",
    function()
      Snacks.explorer()
    end,
    desc = "Toggle 'snacks explorer",
  },
  {
    "<leader>:",
    function()
      Snacks.picker.command_history()
    end,
    desc = "Command history",
  },
  {
    "<leader>k",
    function()
      Snacks.picker.keymaps { layout = "ivy" }
    end,
    desc = "Keymaps",
  },
  {
    "<leader>h",
    function()
      Snacks.picker.help()
    end,
    desc = "Help pages",
  },

  ------- Scratch
  {
    "\\.",
    function()
      Snacks.scratch()
    end,
    desc = "Toggle 'scratch buffer'",
  },
  {
    "<leader>,",
    function()
      Snacks.scratch.select()
    end,
    desc = "Scratch buffer",
  },
  {
    "<leader>po",
    function()
      local file = vault_main .. "/Flows/TODO.md"
      -- The pad saves on close, and that save fails when the folder is missing.
      if vault_main == "" or vim.fn.isdirectory(vim.fs.dirname(file)) == 0 then
        vim.notify("No TODO pad: its folder is missing: " .. vim.fs.dirname(file), vim.log.levels.ERROR)
        return
      end
      Snacks.scratch { icon = " ", name = "Todo", ft = "markdown", file = file }
    end,
    desc = "Open TODO pad",
  },

  ------- Notifications
  {
    "<leader>nn",
    function()
      Snacks.notifier.show_history()
    end,
    desc = "Notifications",
  },
  {
    "<leader>ns",
    function()
      Snacks.picker.notifications()
    end,
    desc = "Notification history",
  },
  {
    "<leader>nh",
    function()
      Snacks.notifier.hide()
    end,
    desc = "Hide notifications",
  },

  ---- Projects
  {
    "<leader>pp",
    function()
      Snacks.picker.projects()
    end,
    desc = "List Projects",
  },

  ------- Files
  {
    "<leader><space>",
    function()
      Snacks.picker.smart()
    end,
    desc = "Smart open",
  },
  {
    "<leader>fa",
    function()
      Snacks.picker.files {
        matcher = { sort_empty = true, frecency = false, cwd_bonus = false },
        sort = function(a, b)
          return name_less(a.file, b.file)
        end,
      }
    end,
    desc = "Find alphabetical",
  },
  {
    "<leader>fc",
    function()
      Snacks.picker.files { cwd = vim.fn.stdpath "config" }
    end,
    desc = "Config files",
  },
  {
    "<leader>fr",
    function()
      Snacks.picker.recent()
    end,
    desc = "Recent",
  },
  {
    "<leader>fn",
    function()
      Snacks.rename.rename_file()
    end,
    desc = "Rename current file",
  },
  {
    "<leader>fu",
    function()
      require("snacks").picker.undo()
    end,
    desc = "Undo tree",
  },

  ---- Grep
  {
    "<leader>fg",
    function()
      Snacks.picker.grep()
    end,
    desc = "Grep",
  },
  {
    "<leader>fw",
    function()
      Snacks.picker.grep_word()
    end,
    desc = "Grep word",
    mode = { "n", "x" },
  },

  ---- Git
  {
    "<leader>gg",
    function()
      require("utils.lazygit").open()
    end,
    desc = "Lazygit",
  },
  {
    "<leader>gr",
    function()
      Snacks.picker.git_branches { layout = "select" }
    end,
    desc = "Git branches",
  },
  {
    "<leader>gl",
    function()
      require("utils.lazygit").open { "log" }
    end,
    desc = "Git logs",
  },
  {
    "<leader>gL",
    function()
      require("utils.git_line").log()
    end,
    desc = "Git log line",
  },
  {
    "<leader>gb",
    function()
      require("utils.git_line").blame()
    end,
    desc = "Git blame line",
  },
  {
    "<leader>gs",
    function()
      Snacks.picker.git_status()
    end,
    desc = "Git status",
  },
  {
    "<leader>gS",
    function()
      Snacks.picker.git_stash()
    end,
    desc = "Git stash",
  },
  {
    "<leader>gd",
    function()
      Snacks.picker.git_diff()
    end,
    desc = "Git diff (hunks)",
  },
  {
    "<leader>gf",
    function()
      Snacks.picker.git_log_file()
    end,
    desc = "Git log this file",
  },
  {
    "<leader>go",
    function()
      require("utils.git_online").open()
    end,
    desc = "Git open online",
    mode = { "n", "v" },
  },

  ---- Buffers
  {
    "<leader>c",
    function()
      Snacks.bufdelete()
    end,
    desc = "Buffer close c",
  },
  {
    "<leader>br",
    function()
      Snacks.picker.lines()
    end,
    desc = "Buffer lines (rows)",
  },
  {
    "<leader>bp",
    function()
      Snacks.picker.diagnostics_buffer()
    end,
    desc = "Buffer diagnostics",
  },
  {
    "<leader>bB",
    function()
      Snacks.picker.grep_buffers()
    end,
    desc = "Grep open buffers",
  },
  {
    "<leader>bs",
    function()
      Snacks.picker.buffers()
    end,
    desc = "Buffers",
  },
  {
    "<leader>bd",
    function()
      Snacks.bufdelete()
    end,
    desc = "Deletes...",
  },
  {
    "<leader>bdd",
    function()
      Snacks.bufdelete()
    end,
    desc = "Delete current buffer",
  },
  {
    "<leader>bda",
    function()
      Snacks.bufdelete.all()
    end,
    desc = "Delete all buffers",
  },
  {
    "<leader>bdo",
    function()
      Snacks.bufdelete.other()
    end,
    desc = "Delete other buffers",
  },

  ------- Snack utils│
  {
    '<leader>s"',
    function()
      Snacks.picker.registers()
    end,
    desc = "Registers",
  },
  {
    "<leader>s/",
    function()
      Snacks.picker.search_history()
    end,
    desc = "Search history",
  },
  {
    "<leader>sa",
    function()
      Snacks.picker.autocmds()
    end,
    desc = "Autocmds",
  },
  {
    "<leader>sC",
    function()
      Snacks.picker.commands()
    end,
    desc = "Commands",
  },
  {
    "<leader>sh",
    function()
      Snacks.picker.help()
    end,
    desc = "Help pages",
  },
  {
    "<leader>sH",
    function()
      Snacks.picker.highlights()
    end,
    desc = "Highlights",
  },
  {
    "<leader>si",
    function()
      Snacks.picker.icons()
    end,
    desc = "Icons",
  },
  {
    "<leader>sj",
    function()
      Snacks.picker.jumps()
    end,
    desc = "Jumps",
  },
  {
    "<leader>sk",
    function()
      Snacks.picker.keymaps {
        layout = "vertical",
      }
    end,
    desc = "Keymaps",
  },
  {
    "<leader>sm",
    function()
      Snacks.picker.marks()
    end,
    desc = "Marks",
  },
  {
    "<leader>sM",
    function()
      Snacks.picker.man()
    end,
    desc = "Man pages",
  },
  {
    "<leader>sp",
    function()
      Snacks.picker.lazy()
    end,
    desc = "Plugin specs",
  },
  {
    "<leader>sR",
    function()
      Snacks.picker.resume()
    end,
    desc = "Resume",
  },
  {
    "<leader>ss",
    function()
      require("utils.snippet_picker").open()
    end,
    desc = "Snippets",
  },
  {
    "<D-s>",
    function()
      require("utils.snippet_picker").open()
    end,
    desc = "Snippets",
    mode = { "n", "i" },
  },
  {
    "<leader>su",
    function()
      Snacks.picker.undo()
    end,
    desc = "Undo history",
  },
  {
    "<leader>sc",
    function()
      Snacks.picker.colorschemes()
    end,
    desc = "Colorschemes",
  },

  ---- Other
  {
    "\\z",
    function()
      Snacks.zen()
    end,
    desc = "Toggle 'zen mode'",
  },
  {
    "\\Z",
    function()
      Snacks.zen.zoom()
    end,
    desc = "Toggle 'zoom'",
  },
  {
    "]]",
    function()
      Snacks.words.jump(vim.v.count1)
    end,
    desc = "Next Reference",
    mode = { "n", "t" },
  },
  {
    "[[",
    function()
      Snacks.words.jump(-vim.v.count1)
    end,
    desc = "Prev Reference",
    mode = { "n", "t" },
  },
}

-- Snacks hides an image placement when its buffer leaves every window
-- (placement.lua M:hide sets self.hidden = true) but nothing ever calls M:show(),
-- so an image opened as a file renders blank after switching buffers and coming
-- back. Clear the flag once a window shows the buffer again; hidden is part of the
-- compared state, so this forces a real re-render. Each placement captures
-- self.update at creation, so this must run before the first image opens.
-- Drop once https://github.com/folke/snacks.nvim/pull/2635 lands.
local function fix_image_reshow()
  local P = require "snacks.image.placement"
  local update = P.update
  function P:update()
    if self.hidden and self:ready() and #self:wins() > 0 then
      self.hidden = false
    end
    return update(self)
  end
end

-- Snacks hangs a block's image, such as a rendered mermaid diagram, on the line after
-- the block, skipping lines that placement.lua M:is_concealed reports hidden. It asks
-- treesitter alone, but render-markdown hides a code block's closing fence with a
-- conceal_lines extmark, so the image lands on that hidden line and is never seen. This
-- happens when no line of the block wraps, which is why a wide window shows nothing.
-- Count a line hidden by any extmark's conceal_lines too.
local function fix_image_conceal_lines()
  local P = require "snacks.image.placement"
  local is_concealed = P.is_concealed
  function P:is_concealed(row, col)
    if is_concealed(self, row, col) then
      return true
    end
    local marks = vim.api.nvim_buf_get_extmarks(self.buf, -1, { row, 0 }, { row, -1 }, { details = true })
    for _, m in ipairs(marks) do
      local details = m[4] --[[@as table]]
      if details.conceal_lines ~= nil then
        return true
      end
    end
    return false
  end
end

-- The explorer tree sorts each directory's children in Tree:walk (explorer/tree.lua),
-- directories first with a case-sensitive compare, and offers no option to change it.
-- This copy of walk differs only in its comparator, which uses name_less.
local function fix_explorer_order()
  local Tree = getmetatable(require "snacks.explorer.tree")
  function Tree:walk(node, fn, opts)
    local abort = fn(node)
    if abort ~= nil then
      return abort
    end
    local children = vim.tbl_values(node.children)
    table.sort(children, function(a, b)
      return name_less(a.name, b.name)
    end)
    for c, child in ipairs(children) do
      child.last = c == #children
      if child.dir and (child.open or (opts and opts.all)) then
        abort = self:walk(child, fn, opts)
      else
        abort = fn(child)
      end
      if abort then
        return true
      end
    end
    return false
  end
end

-- While searching, the explorer orders matches by a hierarchical key that prefixes
-- each directory name with "!" and each file name with "#", putting directories first.
-- Compare the keys with both markers treated alike, by name_less.
local function explorer_search_sort(a, b)
  local ak = (a.sort or ""):gsub("[!#]", "\1")
  local bk = (b.sort or ""):gsub("[!#]", "\1")
  if ak ~= bk then
    return name_less(ak, bk)
  end
  return (a.idx or 0) < (b.idx or 0)
end

function M.config(_, opts)
  opts.picker.sources.explorer.sort = explorer_search_sort
  require("snacks").setup(opts)
  -- The box of a yes-or-no question is 60 columns wide and cuts a longer one from the left,
  -- which loses the verb, so a path in it is shown by its last name.
  local util = require "snacks.picker.util"
  local confirm = util.confirm
  util.confirm = function(prompt, fn)
    return confirm((prompt:gsub("`[^`]*/([^`/]+)`", "`%1`")), fn)
  end
  fix_image_reshow()
  fix_image_conceal_lines()
  fix_explorer_order()
end

return M
