local helper = require "utils.functions"
require "utils.mermaid_fold"
require "utils.mini_files_watch"
require "utils.mini_files_keep"

vim.api.nvim_create_autocmd("FileType", {
  pattern = { "markdown", "text", "gitcommit" },
  callback = function()
    vim.opt_local.wrap = true
  end,
})

vim.api.nvim_create_autocmd("User", {
  pattern = "VeryLazy",
  callback = function()
    vim.api.nvim_create_user_command("CreateOrOpenNote", function(opts)
      local title = opts.args
      if title == "" then
        vim.notify("Please provide a title.", vim.log.levels.WARN)
        return
      end

      -- A folder made in place of a missing vault, such as an unmounted one, would hold
      -- notes that the vault never gets.
      local vault_main = vim.env.VAULT_MAIN or ""
      if vim.fn.isdirectory(vault_main) == 0 then
        vim.notify("No note created: $VAULT_MAIN is unset or not a folder: " .. vault_main, vim.log.levels.ERROR)
        return
      end
      local inbox_dir = vault_main .. "/§ Inbox/"

      -- Some notes are named by their title's ASCII letters and digits alone, which gives
      -- C and C++ one name. Such a note is this title's only when its head holds the title.
      local ascii_name = title:gsub("[^A-Za-z0-9 ]", "") .. ".md"
      local head = vim.fn.filereadable(inbox_dir .. ascii_name) == 1
          and vim.fn.readfile(inbox_dir .. ascii_name, "", 12)
        or {}
      local is_same = vim.iter(head):any(function(line)
        return vim.trim(line:gsub("^aliases:", ""):gsub("^%s*%- ", ""):gsub("^#", "")) == title
      end)

      -- Otherwise only what a file name, or an Obsidian link to it, cannot hold is dropped.
      local filename = is_same and ascii_name
        or vim.trim(title:gsub('[%c/\\:*?"<>|#^%[%]]', ""):gsub("^%.+", "")) .. ".md"
      if filename == ".md" then
        vim.notify("No note created: the title has no character a file name can hold.", vim.log.levels.WARN)
        return
      end
      local path = inbox_dir .. filename

      if vim.fn.filereadable(path) == 1 then
        if filename == ascii_name and not is_same then
          vim.notify(
            ("%s exists, but its head does not hold the title '%s'"):format(filename, title),
            vim.log.levels.WARN
          )
        else
          vim.notify("Note exists: " .. filename, vim.log.levels.INFO)
        end
        vim.cmd.edit(vim.fn.fnameescape(path))
        return
      end

      -- Random bytes from the system: math.random repeats its sequence in editors that
      -- start in the same second, and two notes with one id make their links ambiguous.
      local charset = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
      local id = assert(vim.uv.random(8)):gsub(".", function(byte)
        local n = byte:byte() % #charset + 1
        return charset:sub(n, n)
      end)
      local full_id = "nvm-" .. id

      -- Make sure inbox directory exists
      vim.fn.mkdir(inbox_dir, "p")

      -- Write frontmatter and title. The aliases are a list, as obsidian.nvim writes them:
      -- its rename rewrites a header on disk line for line, so one that grows would
      -- overwrite the first lines of the text.
      local lines = {
        "---",
        "id: " .. full_id,
        "aliases:",
        '  - "' .. title:gsub('[\\"]', "\\%0") .. '"',
        "tags: []",
        "---",
        "",
        "# " .. title,
        "",
      }
      vim.fn.writefile(lines, path)

      vim.notify("New note created: " .. filename, vim.log.levels.INFO)
      vim.cmd.edit(vim.fn.fnameescape(path))
      vim.cmd "normal! G" -- to the empty line under the title
    end, { nargs = "*" })
  end,
})

-- Mini files
MiniFiles = MiniFiles

vim.api.nvim_create_autocmd("User", {
  pattern = "VeryLazy",
  callback = function()
    -- Setup some globals for debugging (lazy-loaded)
    _G.dd = function(...)
      Snacks.debug.inspect(...)
    end
    _G.bt = function()
      Snacks.debug.backtrace()
    end
    vim.print = _G.dd -- Override print to use snacks for `:=` command
    Snacks.toggle.diagnostics():map "\\p"
    -- Markdown and other filetypes use conceallevel to make text easier to read:
    Snacks.toggle.option("conceallevel", { off = 0, on = vim.o.conceallevel > 0 and vim.o.conceallevel or 1 }):map "\\v"
    Snacks.toggle.treesitter():map "\\T"
    -- Every buffer at once, and the ones opened later; Snacks' own inlay_hints toggle
    -- changes only the current buffer:
    Snacks.toggle({
      id = "inlay_hints",
      name = "Inlay Hints",
      get = function()
        return vim.lsp.inlay_hint.is_enabled()
      end,
      set = function(state)
        vim.lsp.inlay_hint.enable(state)
      end,
    }):map "\\y"
    Snacks.toggle.indent():map "\\I"
    Snacks.toggle.dim():map "\\D"
    -- Mouse off frees the terminal's native text selection; on restores the configured mode:
    Snacks.toggle.option("mouse", { name = "Mouse", off = "", on = vim.o.mouse ~= "" and vim.o.mouse or "a" }):map "\\j"
  end,
})

-- Lint
-- https://github.com/mfussenegger/nvim-lint?tab=readme-ov-file#usage
local lint_augroup = vim.api.nvim_create_augroup("lint", { clear = true })
vim.api.nvim_create_autocmd({ "BufEnter", "BufWritePost", "InsertLeave" }, {
  group = lint_augroup,
  callback = function(args)
    local ok, lint = pcall(require, "lint")
    if ok then
      -- golangci-lint resolves imports from the module, so run it from the
      -- go.mod dir; nvim's cwd may be a repo root with the module in a subdir.
      local cwd = vim.bo[args.buf].filetype == "go" and vim.fs.root(args.buf, "go.mod") or nil
      lint.try_lint(nil, { cwd = cwd })
    end
  end,
})

-- go.nvim test floats (guihua): mini.basics starts every terminal in Terminal mode, so
-- once the job exits the first key typed closes the float and the rest of `:q` lands in
-- the code buffer; while it runs, `:q<CR>` goes to the process. Drop to Normal mode on
-- exit so `:q` works once, and let `q` close the float.
local guihua_term_augroup = vim.api.nvim_create_augroup("guihua_term", { clear = true })
vim.api.nvim_create_autocmd("TermOpen", {
  group = guihua_term_augroup,
  callback = function(args)
    if vim.bo[args.buf].filetype ~= "guihua" then
      return
    end
    vim.keymap.set("n", "q", "<cmd>close<cr>", { buffer = args.buf, desc = "Close test output" })
  end,
})
vim.api.nvim_create_autocmd("TermClose", {
  group = guihua_term_augroup,
  callback = function(args)
    if vim.bo[args.buf].filetype ~= "guihua" then
      return
    end
    vim.schedule(function()
      if vim.api.nvim_get_current_buf() == args.buf and vim.api.nvim_get_mode().mode == "t" then
        vim.cmd.stopinsert()
      end
    end)
  end,
})

-- Mini explorer / split
-- Create mappings to modify target window via (custom) split
vim.api.nvim_create_autocmd("User", {
  pattern = "MiniFilesBufferCreate",
  callback = function(args)
    local buf_id = args.data.buf_id
    helper.map_split(buf_id, "<C-h>", "belowright horizontal")
    helper.map_split(buf_id, "<C-v>", "belowright vertical")
    helper.map_split(buf_id, "<C-t>", "tab")
  end,
})

local set_mark = function(id, path, desc)
  MiniFiles.set_bookmark(id, path, { desc = desc })
end
vim.api.nvim_create_autocmd("User", {
  pattern = "MiniFilesExplorerOpen",
  callback = function()
    set_mark("c", vim.fn.stdpath "config", "Config") -- path
    set_mark("w", vim.fn.getcwd, "Working directory") -- callable
    set_mark("~", "~", "Home directory")
  end,
})

-- A file deleted in mini.files closes its buffer the way <leader>x does: each window
-- showing it moves to the next buffer instead of closing. Deleting a directory closes
-- the buffers of every file under it. The file is gone, so unsaved edits are dropped
-- rather than let close_buffer's confirm prompt ask to save it.
vim.api.nvim_create_autocmd("User", {
  pattern = "MiniFilesActionDelete",
  callback = function(args)
    -- Buffer names hold resolved paths (/tmp is /private/tmp), so resolve the deleted
    -- path the same way, through its parent: the path itself no longer exists.
    local from = vim.fs.normalize(args.data.from)
    local parent = vim.uv.fs_realpath(vim.fs.dirname(from))
    if parent then
      from = vim.fs.joinpath(parent, vim.fs.basename(from))
    end
    vim.schedule(function()
      for _, buf in ipairs(vim.api.nvim_list_bufs()) do
        local name = vim.fs.normalize(vim.api.nvim_buf_get_name(buf))
        if name ~= "" and (name == from or vim.startswith(name, from .. "/")) then
          vim.bo[buf].modified = false
          for _, win in ipairs(vim.fn.win_findbuf(buf)) do
            if vim.api.nvim_buf_is_valid(buf) then
              vim.api.nvim_win_call(win, function()
                require("nvchad.tabufline").close_buffer(buf)
              end)
            end
          end
          if vim.api.nvim_buf_is_valid(buf) then
            vim.api.nvim_buf_delete(buf, { force = true })
          end
        end
      end
    end)
  end,
})

-- Neovim writes its history of recent files at exit, and a buffer wiped before then is left
-- out. Write it as each file closes, while its buffer is still listed.
vim.api.nvim_create_autocmd("BufDelete", {
  group = vim.api.nvim_create_augroup("recent_files_keep", { clear = true }),
  callback = function(args)
    local name = vim.api.nvim_buf_get_name(args.buf)
    if vim.bo[args.buf].buftype == "" and name ~= "" then
      -- A failure is left to the write at exit, which reports its own.
      pcall(vim.cmd.wshada)
      -- Neovim reads its list only at startup, and the dashboard can open before the next one.
      local files = vim.tbl_filter(function(file)
        return file ~= name
      end, vim.v.oldfiles)
      vim.v.oldfiles = vim.list_extend({ name }, files)
    end
  end,
})

-- The window to show the dashboard in: the only one, not counting floats and sidebars, when
-- no file is open and nothing is typed in it.
local function empty_window()
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.bo[buf].buflisted and (vim.api.nvim_buf_get_name(buf) ~= "" or vim.bo[buf].modified) then
      return nil
    end
  end
  local wins = vim.tbl_filter(function(win)
    local filetype = vim.bo[vim.api.nvim_win_get_buf(win)].filetype
    return vim.api.nvim_win_get_config(win).relative == "" and not vim.startswith(filetype, "snacks_")
  end, vim.api.nvim_list_wins())
  local buf = #wins == 1 and vim.api.nvim_win_get_buf(wins[1])
  if buf and vim.bo[buf].buftype == "" and vim.api.nvim_buf_get_name(buf) == "" then
    return wins[1], buf
  end
end

-- The dashboard's pictures and its git status are floats over the lines left free for them.
-- Neovim moves a float whose lines are off the screen back onto it, over the text there, so
-- each one is hidden unless all of its lines show.
local function place_dashboard_floats()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    local config = vim.api.nvim_win_get_config(win)
    local filetype = vim.bo[vim.api.nvim_win_get_buf(win)].filetype
    if filetype == "snacks_dashboard" and config.relative == "win" and config.bufpos then
      local shown = vim.fn.getwininfo(config.win)[1]
      local first = config.bufpos[1] + 1
      local hide = first < shown.topline or first + config.height - 1 > shown.topline + shown.height - 1
      if hide ~= config.hide then
        vim.api.nvim_win_set_config(win, { hide = hide })
      end
    end
  end
end

local dashboard_group = vim.api.nvim_create_augroup("dashboard_look", { clear = true })
vim.api.nvim_create_autocmd("WinScrolled", { group = dashboard_group, callback = place_dashboard_floats })
vim.api.nvim_create_autocmd("User", {
  group = dashboard_group,
  pattern = "SnacksDashboardUpdatePost",
  callback = function()
    place_dashboard_floats()
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
      if vim.bo[buf].filetype == "snacks_dashboard" then
        vim.b[buf].miniindentscope_disable = true
      end
    end
  end,
})

-- Neovim writes "[Process exited 0]" over a terminal whose command ended. The dashboard's
-- terminals go without it. One gets its filetype when it is shown, before or after the end.
local function clear_exit_note(args)
  vim.schedule(function()
    if vim.api.nvim_buf_is_valid(args.buf) and vim.bo[args.buf].filetype == "snacks_dashboard" then
      vim.api.nvim_buf_clear_namespace(args.buf, vim.api.nvim_create_namespace "nvim.terminal.exitmsg", 0, -1)
    end
  end)
end
vim.api.nvim_create_autocmd("TermClose", { group = dashboard_group, callback = clear_exit_note })
vim.api.nvim_create_autocmd("FileType", {
  group = dashboard_group,
  pattern = "snacks_dashboard",
  callback = clear_exit_note,
})

-- Hides the tab bar, which has no file to list, until one opens or the dashboard closes.
local function hide_tabline()
  local before = vim.o.showtabline
  if before == 0 then
    return
  end
  vim.o.showtabline = 0
  local group = vim.api.nvim_create_augroup("dashboard_tabline", { clear = true })
  local function restore()
    vim.api.nvim_clear_autocmds { group = group }
    vim.o.showtabline = before
  end
  vim.api.nvim_create_autocmd({ "BufReadPost", "BufNewFile" }, { group = group, callback = restore })
  vim.api.nvim_create_autocmd("User", { group = group, pattern = "SnacksDashboardClosed", callback = restore })
end

-- Closing the last file leaves the dashboard and not an empty page.
vim.api.nvim_create_autocmd("BufDelete", {
  group = vim.api.nvim_create_augroup("dashboard_when_empty", { clear = true }),
  callback = function()
    -- Later, because a session closes every buffer before it opens its own.
    vim.schedule(function()
      local win, buf = empty_window()
      if win and #vim.api.nvim_list_uis() > 0 then
        hide_tabline()
        Snacks.dashboard.open { win = win, buf = buf }
      end
    end)
  end,
})

-- Needed to add comments to sql files
vim.api.nvim_create_autocmd("FileType", {
  pattern = { "sql", "mysql", "plsql" },
  callback = function()
    vim.bo.commentstring = "-- %s"
  end,
})

-- Ghostty ftplugin replacement: wraps vim.treesitter.start() in pcall
-- so it fails gracefully when the parser isn't available.
-- TODO: Remove once bezhermoso/tree-sitter-ghostty adds pcall upstream.
vim.api.nvim_create_autocmd("FileType", {
  pattern = "ghostty",
  callback = function()
    vim.bo.commentstring = "# %s"
    pcall(vim.treesitter.start)
  end,
})

-- Treesitter indent: nvim-treesitter main dropped `indent = { enable = true }`.
-- Only set it where a parser exists, so other filetypes keep their own indentexpr.
vim.api.nvim_create_autocmd("FileType", {
  callback = function(args)
    local lang = vim.treesitter.language.get_lang(args.match)
    if lang and vim.treesitter.language.add(lang) then
      vim.bo[args.buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
    end
  end,
})

-- Selection/cursor backgrounds per theme type: the dark navies are unreadable on a light
-- theme. Folded lines get a distinct bg; CursorLine shows through when cursor is on one.
local hl_bgs = {
  dark = { CursorLine = "#1e2d3e", Visual = "#1e3a5f", Folded = "#262e3d" },
  light = { CursorLine = "#eef1f7", Visual = "#cfe0f5", Folded = "#e6e9f0" },
}

-- mini.jump2d labels per theme type: a soft text color on a shade darker than the editor
-- background, in place of the plugin's bold white on black.
local jump2d_spot = {
  dark = { fg = "#d0dae4", bg = "#141a25" },
  light = { fg = "#6b7280", bg = "#e4e6ea" },
}

-- Cursor-line number per theme type: bold on a background stronger than CursorLine's. A
-- git-changed line keeps its diff color as the text and takes this background (see the
-- cursor-line number mark next to mini.diff's setup in plugins/init.lua).
local cursor_line_nr = {
  dark = { fg = "#ffffff", bg = "#3b4d66", bold = true },
  light = { fg = "#000000", bg = "#c5d0e0", bold = true },
}

-- The current base46 theme's type, "dark" or "light"; "dark" when base46 cannot say.
local function theme_type()
  local ok, ttype = pcall(function()
    return require("base46").get_theme_tb "type"
  end)
  return (ok and hl_bgs[ttype]) and ttype or "dark"
end

local function theme_bgs()
  return hl_bgs[theme_type()]
end

-- Three-way git sign coloring, applied here (not via base46 hl_add) because
-- base46 compiles hl_add at module-load time and can snapshot an empty
-- nvconfig before chadrc merges in, silently dropping the fg. Setting the
-- groups directly after each ColorScheme/theme reload is order-independent
-- and survives theme toggles. See utils/git_committed.lua for the committed
-- layer (HEAD~N vs HEAD); unstaged/staged are gitsigns-native.
--   unstaged  (working vs index) = theme default green / grey / red (warm, bright)
--   staged    (index vs HEAD)    = teal / blue / purple             (cool, bright)
--   committed (HEAD~N vs HEAD)   = muted green / slate / rose        (dim, recedes)
local function apply_hl_overrides()
  local bgs = theme_bgs()
  vim.api.nvim_set_hl(0, "CursorLine", { bg = bgs.CursorLine })
  vim.api.nvim_set_hl(0, "CursorLineNr", cursor_line_nr[theme_type()])
  vim.api.nvim_set_hl(0, "Folded", { bg = bgs.Folded })
  vim.api.nvim_set_hl(0, "Visual", { bg = bgs.Visual })

  vim.api.nvim_set_hl(0, "GitSignsStagedAdd", { fg = "#2bb0a3" })
  vim.api.nvim_set_hl(0, "GitSignsStagedChange", { fg = "#5aa2f0" })
  vim.api.nvim_set_hl(0, "GitSignsStagedDelete", { fg = "#b57edc" })

  vim.api.nvim_set_hl(0, "GitSignsCommittedAdd", { fg = "#5f7a5f" })
  vim.api.nvim_set_hl(0, "GitSignsCommittedChange", { fg = "#6a6f8a" })
  vim.api.nvim_set_hl(0, "GitSignsCommittedDelete", { fg = "#8a6a6a" })

  local spot = jump2d_spot[theme_type()]
  vim.api.nvim_set_hl(0, "MiniJump2dSpot", { fg = spot.fg, bg = spot.bg, bold = true })
  vim.api.nvim_set_hl(0, "MiniJump2dSpotUnique", { link = "MiniJump2dSpot" })
end

vim.api.nvim_create_autocmd({ "ColorScheme", "VimEnter" }, {
  callback = function()
    vim.schedule(apply_hl_overrides)
  end,
})

-- NvChad theme toggle (base46) does not fire ColorScheme; it emits this User
-- event after recompiling highlights, so re-apply on it too.
vim.api.nvim_create_autocmd("User", {
  pattern = "NvThemeReload",
  callback = function()
    vim.schedule(apply_hl_overrides)
  end,
})

vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI", "BufEnter", "WinEnter" }, {
  callback = function()
    if vim.fn.foldclosed(vim.fn.line ".") ~= -1 then
      vim.api.nvim_set_hl(0, "Folded", { bg = "NONE" })
    else
      vim.api.nvim_set_hl(0, "Folded", { bg = theme_bgs().Folded })
    end
  end,
})

-- q closes the lists of go.nvim, such as the outline, as it does its test output.
vim.api.nvim_create_autocmd("FileType", {
  pattern = "guihua",
  callback = function(ev)
    vim.schedule(function()
      if vim.api.nvim_buf_is_valid(ev.buf) and vim.fn.maparg("q", "n", false, true).buffer ~= 1 then
        vim.keymap.set("n", "q", "<Cmd>close<CR>", { buffer = ev.buf, desc = "Close" })
      end
    end)
  end,
})

--- LSP
--- reacts to all LSP attaches
vim.api.nvim_create_autocmd("LspAttach", {
  group = vim.api.nvim_create_augroup("UserLspConfig", {}),
  callback = function(ev)
    local client = vim.lsp.get_client_by_id(ev.data.client_id)
    local bufnr = ev.buf
    require("configs.lspconfig_on_attach").on_attach(client, bufnr)
  end,
})
