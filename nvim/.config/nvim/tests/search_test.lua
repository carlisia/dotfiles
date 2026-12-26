local T = dofile(vim.fn.stdpath "config" .. "/tests/lib.lua")

local work = T.dir .. "/work"

-- Opens a picker, waits for its hits, and gives them as "file:line".
local function hits(source, opts)
  local picker = Snacks.picker[source](opts)
  T.wait(5000, function()
    return not picker:is_active() and (picker:count() > 0 or opts.none)
  end)
  local found = vim.tbl_map(function(item)
    return ("%s:%d"):format(vim.fs.basename(item.file), item.pos and item.pos[1] or 0)
  end, picker:items())
  return found, picker
end

local function expect(got, want)
  assert(vim.deep_equal(got, want), vim.inspect(got))
end

-- The rows of the list of keys for a search, as "mode key", with the first one and the picker.
local function keys(search)
  T.wait(2000, function() -- the last list gives the window back
    return vim.bo.buftype == ""
  end)
  local picker = Snacks.picker.keymaps { pattern = search }
  T.wait(5000, function()
    return not picker:is_active() and picker.matcher.pattern ~= "" and picker.list:count() > 0
  end)
  local found = vim.tbl_map(function(item)
    return item.mode .. " " .. item.key
  end, picker:items())
  return found, picker:items()[1], picker
end

T.write(work .. "/todo.go", "// TODO: one\n// FIXME: two\n// TODO: three\n")
T.write(work .. "/.trash/todo.go", "// TODO: gone\n")
T.write(work .. "/.gitignore", "vendor/\n")
T.write(work .. "/vendor/todo.go", "// TODO: of another project\n")
vim.system({ "git", "init", "-q", work }):wait()
T.write(work .. "/what_owner.go", "// TODO(carl): one\n// TODO: two\n// TODO without a colon\n")
T.write(work .. "/b.go", "Charge(total)\nprices[0]\nTotal(nil)\n")
T.write(work .. "/a.go", "total := 1\ncart total\n")
T.write(work .. "/.trash/old.go", "total\n")
T.write(work .. "/bin/trash.go", "package bin\n")
T.write(T.dir .. "/elsewhere/far.md", "far\n")
vim.cmd.cd(work)

T.run {
  {
    "Enter on nothing keeps a list of code places open",
    function()
      vim.cmd.edit "a.go"
      vim.diagnostic.set(vim.api.nvim_create_namespace "test", 0, { { lnum = 0, col = 0, message = "wrong" } })
      local _, picker = hits("diagnostics", {})
      T.wait(2000, function()
        return picker.input.win.buf
      end)
      picker.input:set "@@@" -- letters could match the random name of the test's folder
      picker:find()
      T.wait(300)
      picker:action "confirm"
      T.wait(300)
      local open = not picker.closed
      picker:close()
      vim.diagnostic.reset()
      assert(open and T.said "Nothing found", "it closed")
    end,
  },
  {
    "a todo comment with an owner is listed and marked",
    function()
      local found, picker = hits("todo_comments", { keywords = { "TODO" } })
      picker:close()
      table.sort(found)
      found = vim.tbl_filter(function(hit)
        return hit:find "owner"
      end, found)
      expect(found, { "what_owner.go:1", "what_owner.go:2" })
      local start, _, kind = require("todo-comments.highlight").match "// TODO(carl): one"
      assert(start == 4 and kind == "TODO", vim.inspect { start, kind })
    end,
  },
  {
    "todo comments leave out ignored files, and n goes on to the next one",
    function()
      local found, picker = hits("todo_comments", { keywords = { "TODO" } })
      found = vim.tbl_filter(function(hit)
        return not hit:find "owner"
      end, found)
      expect(found, { "todo.go:1", "todo.go:3" })
      picker:action "confirm"
      T.wait(2000, function()
        return vim.fn.expand "%:t" == "todo.go"
      end)
      vim.cmd "normal! n"
      local at = vim.fn.line "."
      vim.cmd "bwipeout"
      assert(at == 3, "n went to line " .. at)
    end,
  },
  {
    "the list of keys puts a key first that was typed, however it is spelled",
    function()
      vim.cmd "silent! fclose!" -- NvChad's news, shown to a new install, holds the focus
      vim.cmd.edit "a.go"
      vim.keymap.set("n", "gd", "<Nop>", { buffer = 0, desc = "Definition" })
      for search, key in pairs {
        ["<leader>bs"] = "n <Space>bs",
        [">bs"] = "n <Space>bs",
        ["bs"] = "n <Space>bs",
        ["\\c"] = "n <Bslash>c",
        ["c-s"] = "n <C-S>",
        ["ctrl-s"] = "n <C-S>",
        ["tab"] = "n <Tab>",
        ["gd"] = "n gd",
        ["-"] = "n -",
      } do
        local found, _, picker = keys(search)
        picker:close()
        assert(found[1] == key, search .. " gives " .. tostring(found[1]))
      end
    end,
  },
  {
    "a row of the list of keys says what the key does before what it runs",
    function()
      local _, item, picker = keys "<leader>bs"
      local row = ""
      for _, part in ipairs(Snacks.picker.format.keymap and picker.format(item, picker) or {}) do
        row = row .. (part[1] or "")
      end
      picker:close()
      assert(row:find "^n <Space>bs%s+Buffers", row)
    end,
  },
  {
    "the list of keys leaves out a key that the file at hand replaces",
    function()
      vim.cmd.enew()
      vim.keymap.set("n", "<leader>bs", "<Nop>", { buffer = 0, desc = "Own" })
      local found, item, picker = keys "<leader>bs"
      picker:close()
      local same = vim.tbl_filter(function(row)
        return row == "n <Space>bs"
      end, found)
      assert(#same == 1 and item.item.desc == "Own", vim.inspect { same, item.item.desc })
      vim.cmd "stopinsert"
      local others, _, second = keys "<leader>ld"
      second:close()
      assert(not vim.list_contains(others, "n <Space>ld"), "a key that only says what it needs is listed")
    end,
  },
  {
    "Enter on a key of visual mode names the mode, and presses nothing",
    function()
      vim.cmd.edit "a.go"
      local before = T.lines()
      local _, item, picker = keys "move_selection('down"
      assert(item.mode == "x", item.mode)
      picker:action "confirm"
      T.wait(300)
      assert(T.said "visual mode", vim.inspect(T.notes))
      assert(not picker.closed, "the list closed")
      picker:close()
      vim.cmd.edit "a.go"
      assert(T.lines() == before, T.lines())
    end,
  },
  {
    "an open file with trash in its name is in the list of open files",
    function()
      vim.cmd.edit "a.go"
      vim.cmd.edit "bin/trash.go"
      vim.cmd.edit ".trash/old.go"
      local found, picker = hits("buffers", {})
      picker:close()
      table.sort(found)
      found = vim.tbl_filter(function(hit)
        return hit:find "%.go"
      end, found)
      expect(found, { "a.go:1", "trash.go:1" })
    end,
  },
  {
    "an open file from outside the project is in the list of open files",
    function()
      vim.cmd.edit "a.go"
      vim.cmd.edit(T.dir .. "/elsewhere/far.md")
      local found, picker = hits("buffers", {})
      picker:close()
      assert(vim.list_contains(found, "far.md:1"), vim.inspect(found))
    end,
  },
  {
    "Ctrl-u clears the search",
    function()
      local _, picker = hits("files", {})
      T.wait(2000, function()
        return picker.input.win.buf
      end)
      local taken = vim.tbl_filter(function(map)
        return map.lhs == "<C-U>"
      end, vim.api.nvim_buf_get_keymap(picker.input.win.buf, "i"))
      picker:close()
      expect(taken, {})
    end,
  },
  {
    "a line typed after the name of an open file is gone to",
    function()
      vim.cmd.edit "b.go"
      local _, picker = hits("smart", { pattern = "b.go:3" })
      picker:action "confirm"
      T.wait(1000, function()
        return vim.api.nvim_win_get_cursor(0)[1] == 3
      end)
      expect(vim.api.nvim_win_get_cursor(0), { 3, 0 })
    end,
  },
  {
    "text is found as it was typed, and a pattern still is one",
    function()
      for search, want in pairs {
        ["Charge("] = { "b.go:1" },
        ["Charge(total)"] = { "b.go:1" },
        ["prices[0]"] = { "b.go:2" },
        ["Total(nil) -- -g b.go"] = { "b.go:3" },
        ["pri.*0"] = { "b.go:2" },
        ["Charge|prices"] = { "b.go:1", "b.go:2" },
      } do
        local found, picker = hits("grep", { search = search })
        picker:close()
        expect(found, want)
      end
    end,
  },
  {
    "hits are listed by file and line",
    function()
      local want = {}
      for i = 10, 60 do
        T.write(("%s/many/%d.txt"):format(work, i), "lion\n\nlion\n")
        vim.list_extend(want, { ("%d.txt:1"):format(i), ("%d.txt:3"):format(i) })
      end
      local found, picker = hits("grep", { search = "lion" })
      picker:close()
      expect(found, want)
    end,
  },
  {
    "the trash folder is not searched",
    function()
      for source, opts in pairs { grep = { search = "total" }, grep_word = { search = "total" } } do
        local found, picker = hits(source, opts)
        picker:close()
        assert(#found > 0 and not vim.list_contains(found, "old.go:1"), vim.inspect(found))
      end
    end,
  },
  {
    "n goes on from a hit",
    function()
      vim.fn.setreg("/", "older")
      local _, picker = hits("grep", { search = "total -- -g a.go" })
      picker:action "confirm"
      T.wait(1000, function()
        return vim.fn.expand "%:t" == "a.go"
      end)
      T.keys "n"
      expect(vim.api.nvim_win_get_cursor(0), { 2, 5 })
    end,
  },
  {
    "Enter with nothing found keeps the search open",
    function()
      for _, source in ipairs { "grep" } do
        local _, picker = hits(source, { search = "zebra", none = true })
        picker:action "confirm"
        T.wait(200)
        local closed = picker.closed
        picker:close()
        assert(not closed and T.said "Nothing found")
      end
    end,
  },
  {
    "what git ignores is searched only when asked",
    function()
      vim.system({ "git", "init", "-q" }, { cwd = work }):wait()
      T.write(work .. "/.gitignore", "dist\n")
      T.write(work .. "/dist/all.js", "zebra\n")
      local found, picker = hits("grep", { search = "zebra", none = true })
      picker:close()
      expect(found, {})
      found, picker = hits("grep", { search = "zebra", ignored = true })
      picker:close()
      expect(found, { "all.js:1" })
    end,
  },
}
