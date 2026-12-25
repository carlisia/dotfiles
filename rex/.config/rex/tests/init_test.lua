-- Faults against the project board action in init.lua. Run it with: nvim -l init_test.lua
local here = vim.fs.dirname(vim.uv.fs_realpath(debug.getinfo(1, "S").source:sub(2)))
local actions, options, result = {}, nil, nil
local function ignore() end
_G.rex = {
  bind = ignore,
  unbind = ignore,
  set = ignore,
  action = function(action)
    actions[action.name] = action.run
  end,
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
if options.timeout ~= 10 then
  failed = failed + 1
  print "FAIL proj is given a time limit"
end
os.exit(failed > 0 and 1 or 0)
