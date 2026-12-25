local T = dofile(vim.fn.stdpath "config" .. "/tests/lib.lua")

local work, data = T.dir .. "/work", vim.fn.stdpath "data" .. "/mini.files"
local prompts = 0
vim.fn.confirm = function()
  prompts = prompts + 1
  return 1
end

-- Opens dir in the explorer and deletes the line of each named entry.
local function mark_deleted(dir, name)
  MiniFiles.open(dir, false)
  T.wait(300)
  vim.fn.search("/" .. name .. "$")
  vim.api.nvim_buf_set_lines(0, vim.fn.line "." - 1, vim.fn.line ".", false, {})
  -- A screen fires one TextChanged for the first draw and one for the edit; headless, none.
  for _ = 1, 2 do
    vim.api.nvim_exec_autocmds("TextChanged", { buffer = 0 })
  end
end

local function copies()
  local found = {}
  for name, kind in vim.fs.dir(data, { depth = 8 }) do
    if kind == "file" then
      found[T.read(data .. "/" .. name)] = true
    end
  end
  return found
end

T.run {
  {
    "deleting a second file of the same name keeps the first one's copy",
    function()
      T.write(data .. "/trash/README.md", "trashed earlier")
      for _, name in ipairs { "a", "b" } do
        T.write(work .. "/" .. name .. "/README.md", "of " .. name)
        mark_deleted(work .. "/" .. name, "README.md")
        MiniFiles.synchronize()
        MiniFiles.close()
      end
      local found = copies()
      assert(found["of a"] and found["of b"] and found["trashed earlier"], vim.inspect(found))
    end,
  },
  {
    "deleting two files of the same name in one synchronize keeps both copies",
    function()
      T.write(work .. "/c/one/same.md", "of one")
      T.write(work .. "/c/two/same.md", "of two")
      mark_deleted(work .. "/c/one", "same.md")
      MiniFiles.go_out()
      T.wait(100)
      vim.fn.search "/two$"
      MiniFiles.go_in()
      T.wait(200)
      vim.fn.search "/same.md$"
      vim.api.nvim_buf_set_lines(0, vim.fn.line "." - 1, vim.fn.line ".", false, {})
      for _ = 1, 2 do
        vim.api.nvim_exec_autocmds("TextChanged", { buffer = 0 })
      end
      MiniFiles.synchronize()
      T.wait(200)
      MiniFiles.close()
      assert(not T.read(work .. "/c/one/same.md") and not T.read(work .. "/c/two/same.md"), "nothing was deleted")
      local found = copies()
      assert(found["of one"] and found["of two"], vim.inspect(found))
    end,
  },
  {
    "a copy that cannot be kept is reported",
    function()
      local system = vim.system
      vim.system = function(cmd, ...)
        if cmd[1] ~= "cp" then
          return system(cmd, ...)
        end
        return {
          wait = function()
            return { code = 1, stderr = "No space left on device" }
          end,
        }
      end
      T.write(work .. "/d/x.md", "x")
      mark_deleted(work .. "/d", "x.md")
      MiniFiles.synchronize()
      vim.system = system
      MiniFiles.close()
      assert(T.said "No space left on device")
      assert(T.read(data .. "/trash/x.md") == "x")
    end,
  },
  {
    "another program's write leaves a deletion waiting in a folder no window shows",
    function()
      T.write(work .. "/e/a/keep.md", "keep")
      T.write(work .. "/e/b/x.md", "x")
      mark_deleted(work .. "/e/a", "keep.md")
      MiniFiles.go_out()
      T.wait(100)
      vim.fn.search "/b$"
      MiniFiles.go_in()
      T.wait(500)
      prompts = 0
      T.write(work .. "/e/b/agent.md", "agent")
      T.wait(1200)
      assert(prompts == 0, "a prompt opened")
      assert(T.read(work .. "/e/a/keep.md") == "keep")
      MiniFiles.synchronize()
      assert(prompts == 1 and not T.read(work .. "/e/a/keep.md"), "the deletion no longer waits")
      MiniFiles.close()
    end,
  },
}
