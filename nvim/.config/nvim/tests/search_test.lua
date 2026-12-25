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

T.write(work .. "/b.go", "Charge(total)\nprices[0]\nTotal(nil)\n")
T.write(work .. "/a.go", "total := 1\ncart total\n")
T.write(work .. "/.trash/old.go", "total\n")
T.write(work .. "/bin/trash.go", "package bin\n")
T.write(T.dir .. "/elsewhere/far.md", "far\n")
vim.cmd.cd(work)

T.run {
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
