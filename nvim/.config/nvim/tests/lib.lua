local T = { dir = vim.env.TEST_DIR, notes = {} }

function T.write(path, text)
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  local file = assert(io.open(path, "wb"))
  file:write(text)
  file:close()
end

function T.read(path)
  local file = io.open(path, "rb")
  if not file then
    return nil
  end
  local text = file:read "*a"
  file:close()
  return text
end

-- Lets the event loop run for ms, or until cond holds.
function T.wait(ms, cond)
  return vim.wait(ms, cond or function()
    return false
  end, 20)
end

function T.keys(keys)
  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(keys, true, false, true), "mx", false)
end

function T.lines()
  return table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
end

-- Whether a notification since the test began holds text.
function T.said(text)
  return table.concat(T.notes, "\n"):find(text, 1, true) ~= nil
end

function T.answer_yes()
  vim.ui.select = function(_, opts, choose)
    T.prompt = opts.prompt
    choose "Yes"
  end
end

-- Starts a shell command for a Neovim of its own, with $1 as the folder for its state, and
-- returns it without waiting. Its cache is its own too: Neovims that start side by side on one
-- cache can load a module that another is still writing there.
function T.start(script, name)
  local dir = T.dir .. "/" .. name
  vim.fn.mkdir(dir, "p")
  return vim.system({ "sh", "-c", script, "sh", dir }, {
    env = { XDG_CACHE_HOME = dir .. "/cache" },
    text = true,
    timeout = 40000,
  })
end

-- Runs such a command to its end.
function T.child(script, name)
  return T.start(script, name):wait()
end

-- Runs each { name, function } in order once startup is over, then exits: 1 if one failed.
function T.run(tests)
  vim.defer_fn(function()
    local failed = 0
    vim.notify = function(message)
      T.notes[#T.notes + 1] = tostring(message)
    end
    for _, test in ipairs(tests) do
      T.notes = {}
      local ok, err = xpcall(test[2], debug.traceback)
      failed = failed + (ok and 0 or 1)
      io.stdout:write(("\n%s %s\n"):format(ok and "ok  " or "FAIL", test[1]))
      if not ok then
        io.stdout:write(("%s\nnotifications: %s\n"):format(err, vim.inspect(T.notes)))
      end
    end
    io.stdout:flush()
    vim.cmd(failed > 0 and "cquit 1" or "qa!")
  end, 2000)
end

return T
