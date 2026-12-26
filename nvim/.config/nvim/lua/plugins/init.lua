--   @type NvPluginSpec[]
local overrides = require "configs.overrides"
local ufo_custom = require "configs.ufo"
local linterConfig = vim.fn.stdpath "config" .. "/lint"

return {
  -- Overrides of native plugins
  { "lukas-reineke/indent-blankline.nvim", enabled = false },
  { "nvim-telescope/telescope.nvim", enabled = true, opts = require("configs.telescope").opts },
  { "nvim-tree/nvim-tree.lua", enabled = false },
  { "folke/which-key.nvim", enabled = false },
  { "windwp/nvim-autopairs", enabled = false },
  -- NvChad's spec has no build step; without it LuaSnip runs without jsregexp.
  { "L3MON4D3/LuaSnip", build = "make install_jsregexp" },
  {
    "nvim-treesitter/nvim-treesitter",
    branch = "main",
    dependencies = {
      {
        "nvim-treesitter/nvim-treesitter-context", -- Show code context
        opts = {
          enable = true,
          mode = "topline",
          multiline_threshold = 40,
          separator = "-",
        },
      },
    },
    -- A table, not a function: NvChad's :TSInstallAll ignores function opts.
    opts = overrides.treesitter,
  },
  {
    "stevearc/conform.nvim",
    opts = function()
      return overrides.conform
    end,
  },
  {
    "neovim/nvim-lspconfig",
    config = function()
      require("nvchad.configs.lspconfig").defaults()
      require "configs.lspconfig"
    end,
  },
  {
    "mfussenegger/nvim-lint",
    event = { "BufReadPre", "BufNewFile" },
    config = function()
      local lint = require "lint"
      lint.linters_by_ft = {
        markdown = { "markdownlint" },
        yaml = { "yamllint" },
        go = { "golangcilint" },
      }

      local markdownlint = require("lint").linters.markdownlint
      markdownlint.args = {
        "--config=" .. linterConfig .. "/.markdownlint.yaml",
        "--stdin",
      }
      local yamllint = require("lint").linters.yamllint
      yamllint.args = {
        "-c" .. linterConfig .. "/.yamllint.yaml",
        "--stdin",
      }
      -- Preserve nvim-lint's default golangcilint args (they include the
      -- output flags its parser needs). Its target arg is fixed at load time
      -- from nvim's cwd, so decide per buffer instead; the lint autocmd in
      -- utils/autocmds.lua runs Go linting from the module root.
      local golangcilint = require("lint").linters.golangcilint
      local golangci_configs = { ".golangci.yml", ".golangci.yaml", ".golangci.toml", ".golangci.json" }
      local args = vim.deepcopy(golangcilint.args)
      for i, arg in ipairs(args) do
        if type(arg) == "function" then
          -- Lint the whole package when the file is in a module, else the file alone.
          args[i] = function()
            local file = vim.api.nvim_buf_get_name(0)
            return vim.fs.root(0, "go.mod") and vim.fn.fnamemodify(file, ":h") or file
          end
        end
      end
      -- The project's own config wins, found upward from the file the way
      -- golangci-lint searches; otherwise fall back to ours.
      table.insert(args, function()
        local dir = vim.fs.dirname(vim.api.nvim_buf_get_name(0))
        local found = vim.fs.find(golangci_configs, { upward = true, path = dir })[1]
        return "--config=" .. (found or linterConfig .. "/.golangci.yaml")
      end)
      golangcilint.args = args
    end,
  },
  { ---- my own config:
    "hrsh7th/nvim-cmp",
    event = "VimEnter",
    dependencies = {
      "hrsh7th/cmp-cmdline",
    },
    opts = require("configs.completion").cmp,
    config = function(_, opts)
      require("cmp").setup(opts)
      require("configs.completion").config()
    end,
  },

  -----END NATIVE PLUGINS----
  {
    "folke/noice.nvim",
    event = "VeryLazy",
    dependencies = { "MunifTanjim/nui.nvim" },
    config = function()
      require("noice").setup(require("configs.noice").config)
    end,
  },
  {
    "folke/todo-comments.nvim",
    lazy = false,
    event = "VimEnter",
    dependencies = { "nvim-lua/plenary.nvim" },
    config = function()
      -- Go names the owner of a comment: TODO(carl): is one as much as TODO: is.
      require("todo-comments").setup {
        search = { pattern = [[\b(KEYWORDS)(\([^)]*\))?:]] },
        highlight = { pattern = [[.*<((KEYWORDS)%(\([^)]*\))?)\s*:]] },
      }
    end,
    keys = {
      {
        "<leader>pc",
        function()
          Snacks.picker.todo_comments()
        end,
        desc = "List all comments",
      },
      {
        "<leader>pt",
        function()
          Snacks.picker.todo_comments { keywords = { "TODO" } }
        end,
        desc = "List TODO comments",
      },
      {
        "<leader>pf",
        function()
          Snacks.picker.todo_comments { keywords = { "FIX", "FIXME" } }
        end,
        desc = "List Fix/Fixme comments",
      },
    },
  },
  {
    "kevinhwang91/nvim-ufo",
    dependencies = {
      { "kevinhwang91/promise-async" },
      {
        "luukvbaal/statuscol.nvim",
        config = function()
          local builtin = require "statuscol.builtin"
          require("statuscol").setup {
            setopt = true,
            relculright = true,
            segments = {
              { text = { builtin.foldfunc }, click = "v:lua.ScFa" },
              { text = { "%s" }, click = "v:lua.ScSa" },
              { text = { builtin.lnumfunc, " " }, click = "v:lua.ScLa" },
            },
          }
        end,
      },
    },
    keys = ufo_custom.keys,
    event = "BufRead",
    config = function()
      vim.o.fillchars = [[eob: ,fold: ,foldopen:,foldsep: ,foldclose:]]
      vim.o.foldcolumn = "2"
      vim.o.foldlevel = 99
      vim.o.foldlevelstart = 99
      vim.o.foldenable = true
      require("ufo").setup(ufo_custom.config)
    end,
  },
  { "tpope/vim-dadbod" },
  {
    "kristijanhusak/vim-dadbod-ui",
    dependencies = {
      { "tpope/vim-dadbod", lazy = true },
      { "kristijanhusak/vim-dadbod-completion", ft = { "sql", "mysql", "plsql" }, lazy = true },
    },
    cmd = {
      "DBUI",
      "DBUIToggle",
      "DBUIAddConnection",
      "DBUIFindBuffer",
    },
    init = function()
      vim.g.db_ui_show_help = 0
      vim.g.db_ui_win_position = "right"
      vim.g.db_ui_use_nerd_fonts = 1
      vim.g.db_ui_use_nvim_notify = 1

      vim.g.db_ui_tmp_query_location = "~/code/queries"
    end,
  },
  {
    "mfussenegger/nvim-dap",
    dependencies = {
      "leoluz/nvim-dap-go",
      "nvim-neotest/nvim-nio",
      "rcarriga/nvim-dap-ui",
      "theHamsta/nvim-dap-virtual-text",
      "nvim-neotest/nvim-nio",
    },
  },
  {
    "ray-x/go.nvim",
    dependencies = {
      "ray-x/guihua.lua",
      "neovim/nvim-lspconfig",
      "rcarriga/nvim-dap-ui",
      "theHamsta/nvim-dap-virtual-text",
      "nvim-treesitter/nvim-treesitter",
    },
    event = { "CmdlineEnter" },
    ft = { "go", "gomod", "gosum", "gotmpl", "gohtmltmpl", "gotexttmpl" },
    build = ':lua require("go.install").update_all_sync()', -- if you need to install/update all binaries
  },
  -- {
  --   "ray-x/navigator.lua",
  --   requires = {
  --     { "ray-x/guihua.lua", run = "cd lua/fzy && make" },
  --     { "neovim/nvim-lspconfig" },
  --   },
  --   opts = {
  --     width = 0.7,
  --     lsp = {
  --       diagnostic = { enable = true },
  --       rename = { style = "floating-preview" },
  --     },
  --   },
  -- },
  {
    "NeogitOrg/neogit",
    dependencies = {
      "nvim-lua/plenary.nvim", -- required
      "sindrets/diffview.nvim", -- optional - Diff integration

      "echasnovski/mini.pick",
    },
    cmd = {
      "Neogit",
    },
    keys = { { "<leader>gn", "<Cmd>Neogit<CR>", desc = "Neogit" } },
    config = function()
      -- A rejected push means the remote has other commits, so the answer is to pull. The push
      -- menu still has a force switch.
      require("neogit").setup { prompt_force_push = false }
    end,
  },
  {
    "folke/snacks.nvim",
    priority = 1000,
    lazy = false,
    opts = require("configs.snacks").opts,
    keys = require("configs.snacks").keys,
    config = require("configs.snacks").config,
  },
  {
    "echasnovski/mini.nvim",
    version = false,
    lazy = false,
    config = function()
      require("mini.ai").setup(require("configs.mini").ai)
      require("mini.basics").setup(require("configs.mini").basics)
      -- mini.basics' \b flips 'background', which base46 ignores: Nvim then falls back to
      -- its built-in default scheme. Flip the theme's light/dark variant instead.
      vim.keymap.set("n", [[\b]], function()
        require("utils.theme").toggle()
      end, { desc = "Toggle theme (light/dark)" })
      vim.keymap.set("n", "<leader>V", function()
        require("utils.theme").reset()
      end, { desc = "Reset theme to default" })
      vim.api.nvim_create_user_command("ThemeReset", function()
        require("utils.theme").reset()
      end, { desc = "Reset theme to default" })
      -- mini.basics' <C-Left>/<C-Right> resize width by 1 column per press; step by 5.
      -- A count still multiplies: 3<C-Right> widens by 15. <C-Up>/<C-Down> keep
      -- mini.basics' 1-line height resize.
      vim.keymap.set("n", "<C-Left>", function()
        vim.cmd("vertical resize -" .. 5 * vim.v.count1)
      end, { desc = "Decrease window width" })
      vim.keymap.set("n", "<C-Right>", function()
        vim.cmd("vertical resize +" .. 5 * vim.v.count1)
      end, { desc = "Increase window width" })
      -- Option+arrows focus the window in that direction, like mini.basics' <C-hjkl>. They
      -- also work in Terminal mode, where mini.basics starts every terminal.
      local nt = { "n", "t" }
      vim.keymap.set(nt, "<M-Left>", "<Cmd>wincmd h<CR>", { desc = "Focus on left window" })
      vim.keymap.set(nt, "<M-Down>", "<Cmd>wincmd j<CR>", { desc = "Focus on below window" })
      vim.keymap.set(nt, "<M-Up>", "<Cmd>wincmd k<CR>", { desc = "Focus on above window" })
      vim.keymap.set(nt, "<M-Right>", "<Cmd>wincmd l<CR>", { desc = "Focus on right window" })
      -- <C-j>/<C-k> scroll half a page, replacing mini.basics' window focus on them;
      -- Option+arrows above cover window focus.
      vim.keymap.set({ "n", "x" }, "<C-j>", "<C-d>", { desc = "Scroll half page down" })
      vim.keymap.set({ "n", "x" }, "<C-k>", "<C-u>", { desc = "Scroll half page up" })
      require("mini.bracketed").setup()
      require("mini.clue").setup(require("configs.mini").clue)
      require("mini.comment").setup(require("configs.mini").comment)
      require("mini.cursorword").setup()
      require("mini.diff").setup()
      -- mini.diff colors a changed line's number through a sign, and Neovim draws only the
      -- highest-priority sign's number group, so that color hides CursorLineNr. A mark above
      -- mini.diff's priority (199) on the cursor line draws a combined group instead: the
      -- line's diff color as text, on CursorLineNr's background. An unchanged line gets
      -- plain CursorLineNr.
      local culnr_ns = vim.api.nvim_create_namespace "cursorline_nr_over_diff"
      vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI", "BufWinEnter", "WinEnter" }, {
        group = vim.api.nvim_create_augroup("CursorLineNrOverDiff", { clear = true }),
        callback = function(ev)
          vim.api.nvim_buf_clear_namespace(ev.buf, culnr_ns, 0, -1)
          if not vim.wo.cursorline then
            return
          end
          local row = vim.api.nvim_win_get_cursor(0)[1] - 1
          local top, diff_group = -1, nil
          local marks = vim.api.nvim_buf_get_extmarks(
            ev.buf,
            -1,
            { row, 0 },
            { row, -1 },
            { details = true, type = "sign" }
          )
          for _, mark in ipairs(marks) do
            local d = mark[4] or {}
            if d.number_hl_group and (d.priority or 0) > top then
              top, diff_group = d.priority or 0, d.number_hl_group
            end
          end
          local hl = "CursorLineNr"
          if diff_group then
            local base = vim.api.nvim_get_hl(0, { name = "CursorLineNr", link = false })
            local diff = vim.api.nvim_get_hl(0, { name = diff_group, link = false })
            hl = "CursorLineNrOn" .. diff_group
            vim.api.nvim_set_hl(0, hl, { fg = diff.fg, bg = base.bg, bold = base.bold })
          end
          vim.api.nvim_buf_set_extmark(ev.buf, culnr_ns, row, 0, {
            number_hl_group = hl,
            priority = 1000,
          })
        end,
      })
      require("mini.hipatterns").setup(require("configs.mini").hipatterns)
      require("mini.icons").setup()
      require("mini.indentscope").setup()
      require("mini.files").setup(require("configs.mini").files)
      require("mini.jump").setup()
      require("mini.jump2d").setup(require("configs.mini").jump2d)
      require("mini.map").setup(require("configs.mini").map)
      require("mini.move").setup(require("configs.mini").move)
      -- DISABLED mini.notify: its setup() overwrites vim.notify after snacks hooks it,
      -- so Snacks.notifier history (<leader>nn) stays empty. LSP progress is in noice.
      require("mini.operators").setup()
      require("mini.pairs").setup()
      require("mini.sessions").setup(require("configs.mini").sessions)
      require("utils.folder_session").setup()
      require("mini.splitjoin").setup {
        mappings = {
          toggle = "\\k",
          split = "sk",
          join = "sj",
        },
      }
      require("mini.surround").setup()
      -- require("mini.bufremove").setup()
      -- require("mini.git").setup()
      -- require("mini.tabline").setup()
      -- require("mini.trailspace").setup()
      -- require("mini.fuzzy").setup()
      -- require("mini.misc").setup()
    end,
  },
  {
    "isak102/ghostty.nvim",
    -- lazy = false,
    event = "VeryLazy",
    config = function()
      require("ghostty").setup()
    end,
  },
  {
    "bezhermoso/tree-sitter-ghostty",
    -- DISABLED: ftplugin calls vim.treesitter.start() without pcall,
    -- breaking :w and :qa on nvim 0.11.6 when the parser can't build.
    -- Our FileType autocmd in autocmds.lua handles ghostty with pcall.
    -- @TODO: Re-enable once the plugin adds pcall upstream.
    -- Related: https://github.com/NvChad/NvChad/commit/6a0715d
    enabled = false,
    lazy = false,
    build = "make nvim_install",
  },
  -- leet --
  {
    "kawre/leetcode.nvim",
    lazy = false,
    build = ":TSUpdate html",
    dependencies = {
      "nvim-telescope/telescope.nvim",
      "nvim-lua/plenary.nvim",
      "MunifTanjim/nui.nvim",
    },
    config = function()
      require("leetcode").setup {
        lang = "golang",
        picker = { provider = "telescope" },
        -- Reopening a solved problem shows its solution; <leader>LR brings back the starter code.
        editor = { reset_previous_code = false },
        -- The test cases are editable text, where r replaces a character and U is redo.
        keys = { reset_testcases = "<C-r>", use_testcase = "<C-t>" },
        -- Start in a tab of its own when files are open, instead of refusing.
        plugins = { non_standalone = true },
      }
      require("configs.leetcode_signin").setup { browser = "edge" }
      require("configs.leetcode_resume").setup()
      require("configs.leetcode_autosave").setup()
      require("configs.leetcode_list").setup()
      require("configs.leetcode_go_header").setup()
      require("configs.leetcode_editor").setup()
      require("configs.leetcode_console").setup()
      require("configs.leetcode_menu").setup()
      require("configs.leetcode_offline").setup()
      require("configs.leetcode_spinner").setup()
      require("configs.leetcode_info").setup()
      require("configs.leetcode_open").setup()
      require("configs.leetcode_daily").setup()
      require("configs.leetcode_last_submission").setup()
      require("configs.leetcode_random").setup()
    end,
  },
  --- Tools
  {
    "mikavilpas/yazi.nvim",
    event = "VeryLazy",
    dependencies = {
      "folke/snacks.nvim",
    },
    keys = {
      {
        "<leader>yo",
        mode = { "n", "v" },
        "<cmd>Yazi<cr>",
        desc = "Open yazi at the current file",
      },
      {
        -- Open in the current working directory
        "<leader>yw",
        "<cmd>Yazi cwd<cr>",
        desc = "Open the file manager in nvim's working directory",
      },
      {
        "\\,",
        "<cmd>Yazi toggle<cr>",
        desc = "Resume the last yazi session",
      },
    },
    configs = function()
      require("yazi").setup()
    end,
  },
  {
    "ramilito/kubectl.nvim",
    -- The Rust core ships only with release tags; blink.download fetches it.
    version = "2.*",
    dependencies = "saghen/blink.download",
    config = function()
      require("kubectl").setup()
    end,
  },
  {
    "anasinnyk/nvim-k8s-crd",
    dependencies = { "neovim/nvim-lspconfig" },
    config = function()
      require("nvim-k8s-crd").setup {
        cache_dir = "~/.cache/k8s-schemas/", -- Local directory relative to the current working directory
        k8s = {
          file_mask = nil,
        },
      }
    end,
  },
  {
    "someone-stole-my-name/yaml-companion.nvim",
    ft = { "yaml" },
    dependencies = {
      { "neovim/nvim-lspconfig" },
      { "nvim-lua/plenary.nvim" },
      { "nvim-telescope/telescope.nvim" },
    },
    config = function()
      require("yaml-companion").setup {
        lspconfig = {
          capabilities = {
            textDocument = {
              foldingRange = {
                dynamicRegistration = false,
                lineFoldingOnly = true,
              },
            },
          },
        },
      }
    end,
  },
  {
    "hedyhli/outline.nvim",
    cmd = { "Outline", "OutlineOpen" },
    config = function()
      require("outline").setup()
    end,
  },
  --- Lean 4
  {
    "Julian/lean.nvim",
    event = { "BufReadPre *.lean", "BufNewFile *.lean" },
    dependencies = {
      "neovim/nvim-lspconfig",
      "nvim-lua/plenary.nvim",
    },
    -- lean.nvim reads vim.g.lean_config; `opts` would make lazy call the
    -- deprecated require("lean").setup().
    init = function()
      vim.g.lean_config = {
        lsp = {},
        mappings = true,
      }
    end,
  },
  --- Markdown
  {
    "HakonHarnes/img-clip.nvim",
    event = "BufEnter",
    ft = { "markdown" },
    cmd = "PasteImage",
    config = function()
      require("img-clip").setup {
        default = {
          dir_path = "assets",
          relative_to_current_file = true,
          template = "![$FILE_NAME_NO_EXT]($FILE_PATH)",
          show_dir_path_in_prompt = true,
          use_cursor_in_template = false,
          insert_mode_after_paste = false,
          copy_images = true,
          download_images = true,
          drag_and_drop = {
            enabled = true,
            insert_mode = true,
          },
        },
        filetypes = {
          markdown = {
            url_encode_path = true,
            template = "![$FILE_NAME_NO_EXT]($FILE_PATH)",
            download_images = true,
            copy_images = true,
            drag_and_drop = {
              enabled = true,
              insert_mode = true,
            },
          },
        },
      }
      require("utils.functions").quiet_img_clip_paste()
    end,
  },
  {
    "obsidian-nvim/obsidian.nvim",
    version = "*", -- latest release instead of latest commit
    cmd = "Obsidian",
    ft = "markdown",
    dependencies = { "nvim-lua/plenary.nvim" },
    config = function()
      local opts = require("configs.obsidian").opts
      local vault = opts.workspaces[1] and opts.workspaces[1].path or ""
      -- An unset $VAULT_MAIN leaves this empty and obsidian.nvim then
      -- raises FileNotFoundError from inside lazy.nvim's config runner.
      if vault == "" or vim.fn.isdirectory(vault) == 0 then
        vim.notify(
          "obsidian.nvim: vault path is unset or missing, skipping setup. Check $VAULT_MAIN.",
          vim.log.levels.WARN
        )
        return
      end
      require("obsidian").setup(opts)
    end,
  },
  {
    "MeanderingProgrammer/render-markdown.nvim",
    ft = { "markdown" },
    dependencies = {
      "nvim-treesitter/nvim-treesitter",
      "echasnovski/mini.nvim",
      "echasnovski/mini.icons",
    },
    config = function()
      require("render-markdown").setup(require("configs.render-markdown").opts)
    end,
  },
  {
    "iamcco/markdown-preview.nvim",
    cmd = { "MarkdownPreviewToggle", "MarkdownPreview", "MarkdownPreviewStop" },
    config = function()
      vim.fn["mkdp#util#install"]()
    end,
  },
}
