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
os.exit(failed > 0 and 1 or 0)
