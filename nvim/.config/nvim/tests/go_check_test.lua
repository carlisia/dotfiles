local T = dofile(vim.fn.stdpath "config" .. "/tests/lib.lua")
local go_check = require "utils.go_check"

-- A module whose files each hold a hint, but for open.go and those of one platform.
local root = vim.fn.resolve(T.dir) .. "/work/module"
local hint = 'package %s\n\nimport "errors"\n\ntype E struct{}\n\nfunc (*E) Error() string { return "" }\n\n'
  .. "func F(err error) bool {\n\tvar e *E\n\tif errors.As(err, &e) {\n\t\treturn e != nil\n\t}\n\treturn false\n}\n"
T.write(root .. "/go.mod", "module example.com/m\n\ngo 1.26\n")
T.write(root .. "/open.go", "package m\n")
T.write(root .. "/beside.go", hint:format "m")
T.write(root .. "/far/far.go", hint:format "far")
T.write(root .. "/far/far_windows.go", "package far\n")
T.write(root .. "/far/far_darwin.go", "package far\n")

local function quickfix_open()
  return vim.fn.getqflist({ winid = 0 }).winid ~= 0
end

local function names()
  local found = vim.tbl_map(function(item)
    return vim.fs.basename(vim.api.nvim_buf_get_name(item.bufnr))
  end, vim.fn.getqflist())
  table.sort(found)
  return table.concat(found, " ")
end

local function start()
  vim.cmd "silent! %bwipeout!"
  vim.cmd "cclose"
  vim.fn.setqflist({}, "f")
  vim.cmd.edit(root .. "/open.go")
end

T.run {
  {
    "the quickfix toggle lists the hints of files that are not open",
    function()
      start()
      T.keys "\\Q"
      T.wait(30000, function()
        return quickfix_open() or #T.notes > 0
      end)
      assert(quickfix_open(), "the list is not open")
      assert(names() == "beside.go far.go", names())
    end,
  },
  {
    "an open file is left to the server",
    function()
      start()
      vim.cmd.edit(root .. "/far/far.go")
      T.keys "\\Q"
      T.wait(30000, function()
        return quickfix_open()
      end)
      assert(not names():find "far.go", names())
    end,
  },
  {
    "a module with too many files says so",
    function()
      start()
      local max = go_check.max_files
      go_check.max_files = 1
      T.keys "\\Q"
      T.wait(10000, function()
        return #T.notes > 0
      end)
      go_check.max_files = max
      assert(T.said "too many to check")
    end,
  },
  {
    "a search's results get no hints",
    function()
      start()
      vim.fn.setqflist({}, " ", { title = "grep", items = { { text = "found" } } })
      T.keys "\\Q"
      T.wait(3000)
      assert(#vim.fn.getqflist() == 1, names())
    end,
  },
}
