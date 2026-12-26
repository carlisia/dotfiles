local toggles = require "utils.toggles"

local map = vim.keymap.set
local unmap = vim.keymap.del

-- Normal mode move cursor to end of pasted text
map("n", "p", "p`]", { noremap = true, desc = "Paste after, cursor to end" })
map("n", "P", "P`]", { noremap = true, desc = "Paste before, cursor to end" })

-- Visual mode move cursor to end of pasted text
map("v", "p", "p`]", { noremap = true, desc = "Paste over, cursor to end" })
map("v", "P", "P`]", { noremap = true, desc = "Paste over, keep register, cursor to end" })

map("n", "<leader>;", ":", { desc = "CMD enter command mode" })
map("i", "jk", "<ESC>", { desc = "Exit insert mode" })
map("i", "kj", "<ESC>", { desc = "Exit insert mode" })
map("n", "<Esc>", "<cmd>noh<CR>", { desc = "Clear highlights" })
map({ "n", "v" }, "\\a", toggles.autocomplete, { desc = "Toggle 'autocomplete'" })
map({ "n", "v" }, "\\u", "<Cmd>DBUIToggle<CR>", { desc = "Toggle 'DB ui'" })
map({ "n", "v" }, "\\q", toggles.loclist, { desc = "Toggle 'loclist'" })
map({ "n", "v" }, "\\Q", toggles.quickfix, { desc = "Toggle 'quickfix'" })
-- :restart saves the session, restarts Nvim, and restores it. It stops at unsaved text, and
-- its error does not reach the screen, so it is shown as a notification. A session cannot
-- restore LeetCode, so an Nvim started for it comes back to its menu, with ! for no session.
-- A restart that stops has already made a temporary file the open session; the real one goes
-- back in its place, or later changes to the layout would be saved to the temporary file.
map("n", "\\R", function()
  local session = vim.v.this_session
  local ok, err = pcall(vim.cmd.restart, { bang = vim.fn.argv(0) == "leetcode.nvim" })
  if not ok then
    vim.v.this_session = session
    vim.notify("Not restarted. " .. tostring(err):gsub("^.-(E%d+:)", "%1"), vim.log.levels.WARN)
  end
end, { desc = "Restart" })
-- \S takes over spell from mini.basics' \s; \s opens the Ctrl-w window menu instead.
-- remap = true so the keys reach mini.clue's <C-w> trigger.
map("n", "\\S", "<Cmd>setlocal spell! spell?<CR>", { desc = "Toggle 'spell'" })
map("n", "\\s", "<C-w>", { remap = true, desc = "Window commands (Ctrl-w)" })

unmap({ "n", "v", "o" }, "gc")
unmap("n", "gcc")

map({ "n", "v" }, "<Tab>", "za", { desc = "Toggle fold" })
map({ "n", "v" }, "U", "<C-r>", { desc = "Redo" })

---- vault keys that need no open note, so they work in any buffer and on the dashboard
local vault_keys = require "utils.lsp_bindings_markdown"
for key, entry in pairs(vault_keys.notes_dashboards) do
  map("n", "<leader>" .. key, entry[1], { desc = entry[2] })
end
for _, key in ipairs { "on", "odt", "odd", "odm", "ody", "og", "os", "otn" } do
  local entry = vault_keys.obsidian_workflows[key]
  map("n", "<leader>" .. key, entry[1], { desc = entry[2] })
end

---- The keys of a language server and of Go, which a buffer gets once a server runs in it.
-- Elsewhere each says what it needs: Neovim would take an unmapped one letter by letter, and
-- <leader>ld would then be a d that waits to delete.
local code_keys = require "utils.lsp_bindings_general"
local function needs(lhs, what)
  if vim.tbl_isempty(vim.fn.maparg(lhs, "n", false, true)) then
    map("n", lhs, function()
      vim.notify(("%s needs %s"):format(lhs, what), vim.log.levels.WARN)
    end, { desc = "Needs " .. what })
  end
end
local server = "a language server, and none runs here"
for _, lhs in pairs(code_keys.lsp_keys) do
  needs(lhs, server)
end
for _, lhs in ipairs { "la", "ln", "lg", "ra", "D", "wa", "wr", "wl" } do
  needs("<leader>" .. lhs, server)
end
for _, lhs in pairs(code_keys.go_keys) do
  needs(lhs, "a Go file with gopls running")
end

---- nvchad theme switcher
map("n", "<leader>v", function()
  require("utils.theme").use_safe_replace()
  require("nvchad.themes").open()
end, { desc = "Theme switcher" })

---- nvchad tabufline ------ buffers --------
map("n", "<leader>x", function()
  require("nvchad.tabufline").close_buffer()
end, { desc = "Buffer close x" })

map("n", "<M-Tab>", function()
  require("nvchad.tabufline").next()
end, { desc = "buffer goto next", noremap = true })

map("n", "<leader>bh", function()
  local current_win = vim.api.nvim_get_current_win()
  local buf = vim.api.nvim_get_current_buf()

  -- Try to move left; if fails, create the split
  vim.cmd "wincmd h"
  local new_win = vim.api.nvim_get_current_win()

  if new_win == current_win then
    vim.cmd "leftabove vsplit"
  end

  vim.cmd "wincmd h"
  vim.cmd("buffer " .. buf)
end, { desc = "Send to <--" })

map("n", "<leader>bl", function()
  local current_win = vim.api.nvim_get_current_win()
  local buf = vim.api.nvim_get_current_buf()

  -- Try to move right; if fails, create the split
  vim.cmd "wincmd l"
  local new_win = vim.api.nvim_get_current_win()

  if new_win == current_win then
    -- No right split existed, so create one
    vim.cmd "vsplit"
  end

  -- Now go to the right (new or existing) and load buffer
  vim.cmd "wincmd l"
  vim.cmd("buffer " .. buf)
end, { desc = "Send to -->" })

map("n", "<leader>bn", "<cmd>enew<CR>", { desc = "buffer new" })
map("n", "<leader>bt", function()
  local ok, err = pcall(vim.cmd.buffer, "#")
  if not ok then
    local none = err:find "E23:" or err:find "E8[456]:"
    vim.notify(none and "No other file to go to" or err:gsub("^.-(E%d+:)", "%1"), vim.log.levels.WARN)
  end
end, { desc = "Toggle buffers" })
map("n", "<leader>fs", "<cmd>normal! ggVG<CR>", { desc = "Select all" })
map("n", "<leader>fy", ":%y+<CR>", { desc = "Yank all" })
map("n", "<leader>fp", 'gg"_dG"+P', { desc = "Replace all" })
-- copy_path copies the current buffer's file path, shaped by the fnamemodify()
-- modifier mods, to the system clipboard.
local function copy_path(mods, root_fallback)
  return function()
    local name = vim.api.nvim_buf_get_name(0)
    local path
    if root_fallback and (name == "" or vim.bo.buftype ~= "") then
      -- No file in this window (empty, dashboard, explorer, terminal): copy the
      -- project root instead, the nearest .git ancestor of cwd, else cwd itself.
      local cwd = vim.fn.getcwd()
      path = vim.fs.root(cwd, ".git") or cwd
    elseif name == "" then
      vim.notify("No file path to copy", vim.log.levels.INFO)
      return
    else
      path = vim.fn.fnamemodify(name, mods)
    end
    vim.fn.setreg("+", path)
    vim.notify("Copied: " .. path, vim.log.levels.INFO)
  end
end
map("n", "<leader>ff", copy_path(":p", true), { desc = "Copy full file path" })
map("n", "<leader>fF", copy_path ":~:.", { desc = "Copy relative file path" })
map("n", "<C-s>", "<cmd>w<CR>", { desc = "Save file" })

map("n", "<leader>f%", function()
  local pattern
  vim.ui.input({ prompt = "Substitute pattern: " }, function(input1)
    if not input1 or input1 == "" then
      return
    end
    pattern = input1

    local valid, line = pcall(vim.fn.search, pattern, "nw")
    if not valid or line == 0 then
      vim.notify(("%s: %s"):format(valid and "Not in this file" or "Not a valid pattern", pattern), vim.log.levels.WARN)
      return
    end
    local match_id = vim.fn.matchadd("IncSearch", pattern)

    vim.ui.input({ prompt = "Replace with (empty removes it): " }, function(input2)
      if not input2 then
        vim.notify("Substitution cancelled", vim.log.levels.INFO)
        vim.fn.matchdelete(match_id)
        return
      end

      -- "/" ends each part of :s, so one typed as text is escaped.
      local view = vim.fn.winsaveview()
      local ok, err = pcall(vim.cmd, ("%%s/%s/%s/g"):format(vim.fn.escape(pattern, "/"), vim.fn.escape(input2, "/")))
      vim.fn.winrestview(view)
      if not ok then
        vim.notify("Substitution failed: " .. tostring(err), vim.log.levels.ERROR)
      end
      vim.defer_fn(function()
        vim.fn.matchdelete(match_id)
      end, 300)
    end)
  end)
end, { desc = "Substitute in file" })

vim.keymap.set("n", "<leader>fd", function()
  local buf = vim.api.nvim_get_current_buf()
  local file = vim.api.nvim_buf_get_name(buf)
  if file == "" then
    vim.notify("No file to trash", vim.log.levels.INFO)
    return
  end

  local project_relative_path = vim.fn.fnamemodify(file, ":~:.")
  vim.ui.select({ "No", "Yes" }, {
    prompt = "Moving to Trash:\n" .. project_relative_path .. "\n\n- Are you sure?",
  }, function(choice)
    if choice ~= "Yes" then
      vim.notify("Move to trash cancelled", vim.log.levels.INFO)
      return
    end

    require("utils.trash").put(file, function(err)
      if err then
        -- The file is still there, and the buffer may hold the only copy of its edits.
        vim.notify("Could not trash " .. project_relative_path .. ": " .. err, vim.log.levels.ERROR)
        return
      end
      vim.notify("Moved to trash: " .. project_relative_path, vim.log.levels.INFO)
      -- outline.nvim loads on :Outline, so before that OutlineClose is not a command.
      if vim.fn.exists ":OutlineClose" == 2 then
        vim.cmd "OutlineClose"
      end
      if not vim.api.nvim_buf_is_valid(buf) then
        return
      end
      -- The file is gone, so unsaved edits have nowhere to go: drop them rather than
      -- let close_buffer's confirm prompt ask to save a trashed file.
      vim.bo[buf].modified = false
      if vim.api.nvim_get_current_buf() == buf then
        -- Like <leader>x: the window moves to the next buffer instead of closing.
        require("nvchad.tabufline").close_buffer(buf)
      else
        vim.api.nvim_buf_delete(buf, { force = true })
      end
    end)
  end)
end, { desc = "Delete file" })

---- Terminal
local term = require "nvchad.term"
map({ "n", "t" }, "<M-f>", function() -- float
  term.toggle { pos = "float", id = "floatTerm" }
end, { desc = "Toggle floating term" })
map({ "n", "t" }, "<M-b>", function() -- bottom
  term.toggle { pos = "sp", id = "htoggleTerm" }
end, { desc = "Toggle horizontal term" })
map({ "n", "t" }, "<M-s>", function() -- side
  term.toggle { pos = "vsp", id = "vtoggleTerm" }
end, { desc = "Toggle vertical term" })

---- mini
map("n", "\\e", toggles.mini_explorer, { desc = "Toggle 'mini explorer'" })

map("n", "\\m", toggles.mini_map, { desc = "Toggle 'mini map'" })
map("n", "<leader>mm", toggles.mini_map, { desc = "Toggle 'mini map'" })
map("n", "\\M", toggles.mini_map_focus, { desc = "Focus 'mini map'" })
map("n", "\\f", toggles.folds, { desc = "Toggle 'folds'" })
map("n", "\\o", "<cmd>Outline!<cr>", { desc = "Toggle 'outline'" })

local session_keys = require "utils.session_keys"
map("n", "<leader>-a", session_keys.add, { desc = "Add a session" })
map("n", "<leader>-d", session_keys.delete, { desc = "Delete a session" })
map("n", "<leader>-s", session_keys.select, { desc = "Select a session" })
map("n", "<leader>-u", session_keys.update, { desc = "Update the session" })
map("n", "<leader>-p", session_keys.latest, { desc = "Pop the latest session" })

---- LeetCode
-- :Leet takes no subcommand until LeetCode is started, so any of these keys starts it first.
-- The ones that need no open problem then do their work as soon as it has signed in.
local function leet(command, needs_problem)
  return function()
    if vim.api.nvim_get_commands({}).Leet.nargs == "0" then
      vim.cmd "Leet"
      if needs_problem == false then
        require("configs.leetcode_signin").once_signed_in("Leet " .. command)
      end
      return
    end
    local ok, err = pcall(vim.cmd, "Leet " .. command)
    if not ok then
      vim.notify("LeetCode: " .. tostring(err):gsub("^.*: ", ""), vim.log.levels.WARN)
    end
  end
end
map("n", "<leader>Lr", leet "run", { desc = "Run solution" })
map("n", "<leader>Ls", leet "submit", { desc = "Submit solution" })
map("n", "<leader>Lc", leet "console", { desc = "Console" })
map("n", "<leader>Ld", leet "desc", { desc = "Toggle description" })
map("n", "<leader>Lh", leet "hints", { desc = "Hints" })
map("n", "<leader>Li", leet "info", { desc = "Question info" })
map("n", "<leader>Ll", leet("list", false), { desc = "List problems" })
map("n", "<leader>Lq", leet("daily", false), { desc = "Question of the day" })
map("n", "<leader>Lx", leet("random", false), { desc = "Random unsolved problem" })
map("n", "<leader>Lm", leet "menu", { desc = "Menu" })
map("n", "<leader>Lb", leet "last_submit", { desc = "Bring back last submission" })
map("n", "<leader>LR", leet "reset", { desc = "Reset to starter code" })
map("n", "<leader>Lo", leet "open", { desc = "Open in browser" })
map("n", "<leader>Lk", "<cmd>LeetCookieImport<CR>", { desc = "Import cookie (signed out)" })

---- Gitsigns
map("n", "<leader>Gr", "<Cmd>Gitsigns reset_hunk<CR>", { desc = "Reset hunk" })
map("n", "<leader>Gp", "<Cmd>Gitsigns nav_hunk prev<CR>", { desc = "Previous hunk" })
map("n", "<leader>Gn", "<Cmd>Gitsigns nav_hunk next<CR>", { desc = "Next hunk" })
map("n", "<leader>Gs", "<Cmd>Gitsigns stage_hunk<CR>", { desc = "Stage or unstage hunk" })
map("n", "<leader>Gv", "<Cmd>Gitsigns preview_hunk<CR>", { desc = "View old text of hunk" })
map("n", "<leader>Gb", function()
  require("utils.git_committed").reset(true)
end, { desc = "Clear committed-history overlay" })
map("n", "<leader>Gc", function()
  vim.ui.input({ prompt = "Commits back: " }, function(num)
    if num and num ~= "" then
      -- Overlay committed history (HEAD~N vs HEAD) instead of change_base:
      -- moving the base to a commit disables gitsigns' staged layer, which
      -- would collapse committed and uncommitted changes into one color.
      require("utils.git_committed").set_depth(num, true)
    end
  end)
end, { desc = "Show committed history ~N" })
