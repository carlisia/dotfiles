-- Tests of the actions and key bindings in init.lua. Run it with: nvim -l init_test.lua
local here = vim.fs.dirname(vim.uv.fs_realpath(debug.getinfo(1, "S").source:sub(2)))
local actions, options, result = {}, nil, nil
local bound = {}
local went, picked
local function ignore() end
_G.rex = {
  bind = function(key, name, args)
    bound[key] = { name, args }
  end,
  unbind = ignore,
  set = ignore,
  action = function(action)
    actions[action.name] = action.run
  end,
  session = {
    view = function()
      local windows = { { window_id = "w1", label = "A - one" }, { window_id = "w2", label = "AB - two" } }
      return { session_id = "s1", windows = windows }
    end,
  },
  client = {
    queue = function(_, args)
      went = args.window_id
    end,
  },
  ui = {
    pick = function(args)
      return picked(args)
    end,
  },
  exec = function(_, opts)
    options = opts
    return result
  end,
}
dofile(here .. "/../init.lua")

local failed = 0
local function check(name, want, given)
  result = given
  local ok, err = pcall(actions.proj_board, { block_id = "p1" })
  local good = want == (ok and "" or err)
  failed = failed + (good and 0 or 1)
  print((good and "ok   " or "FAIL ") .. name .. (good and "" or ": " .. tostring(err)))
end
check("the board opens", "", { code = 0, stderr = "" })
check("an error from proj is shown", "no projects", { code = 3, stderr = "no projects" })
check("a silent failure is named", "proj board ended with exit code 3", { code = 3, stderr = "" })
check("a kill is named", "proj board ended with SIGKILL", { code = -1, signal = "SIGKILL", stderr = "" })
local hung = { code = -1, signal = "SIGTERM", stderr = "", timed_out = true }
check("a hang is ended and named", "proj board did not answer in 10 seconds", hung)
local loose, held = bound["cmd+j>b"], bound["cmd+j>cmd+b"]
if not vim.deep_equal({ "goto_tab_letter", { letter = "b" } }, held) or not vim.deep_equal(loose, held) then
  failed = failed + 1
  print "FAIL a letter pressed with cmd still down goes to its tab"
end

local function goes(name, want, want_err, args, pick)
  went, picked = nil, pick
  local ok, err = pcall(actions.goto_tab_letter, {}, args)
  local good = went == want and want_err == (ok and "" or err)
  failed = failed + (good and 0 or 1)
  print((good and "ok   " or "FAIL ") .. name .. (good and "" or ": " .. tostring(err)))
end
goes("a letter goes to its tab", "w1", "", { letter = "a" })
goes("a letter without a tab is named", nil, "no tab Q", { letter = "q" })
goes("without a letter, the tab is picked from a list", "w2", "", {}, function(args)
  return args.items[2].title == "AB - two" and args.items[2].id
end)
goes("a list that is closed goes nowhere", nil, "", {}, function()
  return nil, "cancelled"
end)
goes("a list that cannot be shown is named", nil, "cannot list the tabs: no_client", {}, function()
  return nil, "no_client"
end)
if options.timeout ~= 10 then
  failed = failed + 1
  print "FAIL proj is given a time limit"
end

-- The tests of a project: `files` are made in a folder, and the key is pressed in its "sub".
local closed, ran
rex.layout = { block = function(block) return block end }
rex.session.view = function()
  local blocks = { { block_id = "p1" }, { block_id = "p2" }, { block_id = "p3" } }
  local other = { window_id = "w2", layers = { { blocks = { { block_id = "p4" } } } } }
  return { windows = { { window_id = "w1", layers = { { blocks = blocks } } }, other } }
end
rex.session.describe_block = function(args)
  local labels = { p1 = "A1 - vim", p2 = "A2 - tests", p3 = "A3 - my tests", p4 = "B1 - tests" }
  return { block = { label = labels[args.block_id] } }
end
rex.session.new_split = function(args)
  ran = args.layout.options
  return { block_ids = { "p9" } }
end
local function tests(name, files, args, want_cmd, want_dir, told)
  local root = vim.uv.fs_realpath(vim.fn.tempname():match "^(.*)/") .. "/" .. name:gsub("%W", "-")
  vim.fn.mkdir(root .. "/sub", "p")
  for file, text in pairs(files) do
    vim.fn.writefile(vim.split(text, "\n"), root .. "/" .. file)
  end
  closed, ran = {}, nil
  rex.call = function(method, a)
    if method == "block.close" then
      table.insert(closed, a.block_id)
      return {}
    end
    if a.method == "pwd" then return told and { pwd = "file://mac" .. (root .. "/sub"):gsub("sub$", "s%%75b") } end
    return { foreground = not told and { cwd = root .. "/sub" } or nil }
  end
  local ok, err = pcall(actions.run_tests, { session_id = "s1", block_id = "p1" }, args)
  local good
  if want_cmd then
    good = ok and ran.command[6] == want_cmd and ran.command[5] == root .. want_dir and ran.cwd == root .. want_dir
    good = good and vim.deep_equal(closed, { "p2" })
  else
    good = not ok and ran == nil and #closed == 0 and err == "no tests found in " .. root .. "/sub or above it"
  end
  failed = failed + (good and 0 or 1)
  print((good and "ok   " or "FAIL ") .. name .. (good and "" or ": " .. tostring(err) .. vim.inspect(ran and ran.command)))
end
local task = "version: '3'\ntasks:\n  test:\n    cmds: [x]"
tests("a Go module is tested from its root", { ["go.mod"] = "module x" }, {}, "go test -race ./...", "")
tests("a Taskfile goes before a Go module", { ["go.mod"] = "module x", ["Taskfile.yml"] = task }, {}, "task test", "")
tests("a Taskfile without tests does not count", { ["go.mod"] = "module x", ["Taskfile.yml"] = "tasks:\n  build:" }, {}, "go test -race ./...", "")
tests("a package with tests", { ["package.json"] = '{"scripts": {"test": "x"}}' }, {}, "npm test", "")
tests("a Makefile with tests", { Makefile = "test:\n\tx" }, {}, "make test", "")
tests("a command of one's own runs where the pane is", { ["go.mod"] = "module x" }, { cmd = "false" }, "false", "/sub")
tests("a pane whose program ended tells its folder", { ["go.mod"] = "module x" }, {}, "go test -race ./...", "", true)
tests("a folder without tests is named", {}, {}, nil)
os.exit(failed > 0 and 1 or 0)
