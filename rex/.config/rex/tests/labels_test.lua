-- Faults against labels.lua and its launch agent. Run it with: nvim -l labels_test.lua
-- A fake Rex holds the sessions in memory, and its timers run on a clock that `run` moves.
local here = vim.fs.dirname(vim.uv.fs_realpath(debug.getinfo(1, "S").source:sub(2)))
local real_open = io.open

local R -- the fake of the test that is running
local function start_rex()
  R = { sessions = {}, labels = {}, process = {}, timers = {}, now = 0, log = {}, dir = vim.fn.tempname() }
  vim.fn.mkdir(R.dir, "p")
  R.state = R.dir .. "/rex/labels.json"
  vim.env.XDG_STATE_HOME = R.dir
end

local function view(session)
  local out = { windows = {} }
  for _, tab in ipairs(R.sessions[session] or {}) do
    local blocks = {}
    for _, pane in ipairs(tab.panes) do
      local block = { block_id = pane, label = R.labels[pane], creator_name = "com.superlogical.terminal" }
      block.flavor = "com.superlogical.terminal.shell"
      table.insert(blocks, block)
    end
    local window = { window_id = tab.id, label = R.labels[tab.id], focused_block_id = tab.panes[1] }
    window.layers = { { kind = "tiled", blocks = blocks } }
    if tab.floating then
      local block = { block_id = tab.floating, label = R.labels[tab.floating] }
      block.creator_name, block.flavor = "com.superlogical.terminal", "com.superlogical.terminal.shell"
      table.insert(window.layers, { kind = "floating", blocks = { block } })
      window.focused_block_id = tab.floating
    end
    table.insert(out.windows, window)
  end
  return out
end

-- Loads labels.lua as a new process would: with the state file, and no memory of its own.
local function start_labels()
  R.handlers, R.timers = {}, {}
  local function set(id, label)
    if label:find "%c" or label:find "\194[\128-\159]" then
      return nil, "label contains control character"
    end
    R.labels[id] = (label:gsub("\194\160$", ""))
    return { revision = 1 }
  end
  _G.rex = {
    json = {
      encode = function(value)
        return vim.json.encode(value)
      end,
      decode = function(text)
        local ok, value = pcall(vim.json.decode, text)
        if ok then
          return value
        end
        return nil, value
      end,
    },
    log = function(_, message)
      table.insert(R.log, tostring(message))
    end,
    on = function(event, fn)
      R.handlers[event] = fn
    end,
    after = function(seconds, fn)
      table.insert(R.timers, { at = R.now + seconds, fn = fn })
      return {}
    end,
    exec = function(argv)
      vim.fn.mkdir(argv[#argv], "p")
    end,
    call = function(method, args)
      if method == "session.list" then
        local list = {}
        for id in pairs(R.sessions) do
          table.insert(list, { session_id = id })
        end
        return { sessions = list }
      elseif args.method == "process" then
        return { foreground = R.process[args.block_id], home = "/home" }
      end
      return { title = "Title", owner = { pid = (R.process[args.block_id] or {}).pid } }
    end,
    session = {
      view = function(args)
        if not R.sessions[args.session_id] then
          return nil, "not found (status=404 code=session_not_found)"
        end
        return view(args.session_id)
      end,
      set_block_label = function(args)
        return set(args.block_id, args.label)
      end,
      set_window_label = function(args)
        return set(args.window_id, args.label)
      end,
    },
  }
  dofile(here .. "/../labels.lua")
end

-- Moves the clock on, running each timer that falls due.
local function run(seconds)
  local stop = R.now + seconds
  while true do
    table.sort(R.timers, function(a, b)
      return a.at < b.at
    end)
    if not R.timers[1] or R.timers[1].at > stop then
      break
    end
    local timer = table.remove(R.timers, 1)
    R.now = timer.at
    timer.fn {}
  end
  R.now = stop
end

local function event(session)
  R.handlers.session_view_changed { session_id = session or "s1" }
  run(1)
end

local function shell(dir)
  return { name = "bash", argv0 = "bash", pid = 1, cwd = "/home/" .. dir }
end
local agent = { name = "claude", argv0 = "claude", pid = 7, cwd = "/home/work" }

-- One session with a pinned tab and pane "w1" and "p1", and another with an agent's pane "p2".
local function pinned()
  start_rex()
  R.sessions = { s1 = { { id = "w1", panes = { "p1" } } }, s2 = { { id = "w2", panes = { "p2" } } } }
  R.labels = { w1 = "Window 1", p1 = "shell", w2 = "Window 2", p2 = "shell" }
  R.process = { p1 = shell "one", p2 = agent }
  start_labels()
  run(1)
  R.labels.w1, R.labels.p1, R.labels.p2 = "Pinned tab", "Pinned pane", "Agent topic"
  event "s1"
  event "s2"
end

local function same(want, got)
  assert(want == got, ("want %s, got %s\nlog: %s"):format(want, tostring(got), table.concat(R.log, "\n")))
end
local function pins_hold()
  same("A - Pinned tab", R.labels.w1)
  same("A1 - Pinned pane", R.labels.p1)
  same("A1 - Agent topic", R.labels.p2)
end
local function restart()
  start_labels()
  run(1)
end
local function said(text)
  assert(table.concat(R.log, "\n"):find(text, 1, true), "not in the log: " .. text .. "\n" .. table.concat(R.log, "\n"))
end

-- Makes writing the state file stop halfway, by a full disk or, with `die`, the end of the script.
local function break_writes(die)
  io.open = function(path, mode)
    local file, err = real_open(path, mode)
    if mode ~= "w" or not file then
      return file, err
    end
    return {
      write = function(_, text)
        file:write(text:sub(1, #text / 2))
        file:flush()
        if die then
          error "killed"
        end
        return nil, "no space left on device"
      end,
      close = function()
        return file:close()
      end,
    }
  end
end

local tests = {
  {
    "chosen names survive a restart, blank names hand back, closed panes are forgotten",
    function()
      pinned()
      restart()
      pins_hold()
      R.labels.w1, R.labels.p1 = "Window 1", "Block 1"
      event()
      same("A - one", R.labels.w1)
      same("A1 - one", R.labels.p1)
      R.sessions.s2 = {}
      R.handlers.block_closed({}, { block_id = "p2" })
      run(1)
      assert(not table.concat(vim.fn.readfile(R.state)):find("Agent topic", 1, true), "still saved")
    end,
  },
  {
    "a kill during a save loses no topic",
    function()
      pinned()
      R.labels.p1 = "Newest"
      break_writes(true)
      pcall(event)
      io.open = real_open
      restart()
      same("A1 - Newest", R.labels.p1)
      same("A - Pinned tab", R.labels.w1)
      same("A1 - Agent topic", R.labels.p2)
    end,
  },
  {
    "a full disk is logged, and the topic is saved once there is room",
    function()
      pinned()
      R.labels.p1 = "Newest"
      break_writes()
      event()
      io.open = real_open
      said "no space left"
      event()
      restart()
      same("A1 - Newest", R.labels.p1)
      same("A - Pinned tab", R.labels.w1)
    end,
  },
  {
    "a damaged state file is kept and logged, and labelling goes on",
    function()
      for _, text in ipairs { "", '{"tabs": {"w1"', "[]", "7", '{"tabs": "x", "panes": {}}' } do
        pinned()
        vim.fn.writefile({ text }, R.state, "b")
        restart()
        said "Kept as"
        same(text, table.concat(vim.fn.readfile(vim.fn.glob(R.state .. ".damaged-*"))))
        R.labels.p1 = "Later"
        event()
        same("A1 - Later", R.labels.p1)
      end
    end,
  },
  {
    "one damaged topic does not cost the others",
    function()
      pinned()
      local saved = vim.json.decode(table.concat(vim.fn.readfile(R.state)))
      saved.panes.p1 = 7
      vim.fn.writefile({ vim.json.encode(saved) }, R.state)
      restart()
      same("A - Pinned tab", R.labels.w1)
      same("A1 - Agent topic", R.labels.p2)
      same("A1 - one", R.labels.p1)
      said "1 damaged topics"
    end,
  },
  {
    "an agent's topic survives a failed or empty answer about its process, and a suspension",
    function()
      pinned()
      local call = rex.call
      for _, answer in ipairs { "fails", "empty" } do
        rex.call = function(method, args)
          if method == "block.method" and args.method == "process" then
            if answer == "fails" then
              return nil, "timeout"
            end
            return {}
          end
          return call(method, args)
        end
        event "s2"
        rex.call = call
        event "s2"
        pins_hold()
      end
      R.process.p2 = shell "work"
      event "s2"
      same("A1 - work", R.labels.p2)
      R.process.p2 = agent
      event "s2"
      pins_hold()
      R.process.p2 = vim.tbl_extend("force", agent, { pid = 8 })
      event "s2"
      same("A1 - Title", R.labels.p2)
    end,
  },
  {
    "a failed view is tried again without another event, and logged when it keeps failing",
    function()
      pinned()
      local good = rex.session.view
      local function bad()
        return nil, "timeout"
      end
      rex.session.view = bad
      R.labels.p1 = "Missed"
      event()
      rex.session.view = good
      run(3)
      same("A1 - Missed", R.labels.p1)
      same(0, #R.log)
      rex.session.view = bad
      event()
      run(60)
      said "timeout"
    end,
  },
  {
    "a label that could not be written does not turn the old one into a chosen name",
    function()
      for _, name in ipairs { "set_block_label", "set_window_label" } do
        for _, lands in ipairs { false, true } do
          start_rex()
          R.sessions = { s1 = { { id = "w1", panes = { "p1" } } } }
          R.labels, R.process = { w1 = "Window 1", p1 = "shell" }, { p1 = shell "one" }
          start_labels()
          run(1)
          local good = rex.session[name]
          rex.session[name] = function(args)
            if lands then
              good(args)
            end
            return nil, "timeout"
          end
          R.process.p1 = shell "two"
          event()
          rex.session[name] = good
          R.process.p1 = shell "three"
          event()
          same("A - three", R.labels.w1)
          same("A1 - three", R.labels.p1)
        end
      end
    end,
  },
  {
    "a name given while a refresh runs is kept",
    function()
      for _, id in ipairs { "p1", "w1" } do
        start_rex()
        R.sessions = { s1 = { { id = "w1", panes = { "p1" } } } }
        R.labels, R.process = { w1 = "Window 1", p1 = "shell" }, { p1 = shell "one" }
        start_labels()
        run(1)
        R.process.p1 = shell "two"
        local good = rex.session.view
        rex.session.view = function(args)
          local seen = good(args)
          rex.session.view = good
          R.labels[id] = "Human choice"
          return seen
        end
        event()
        run(3)
        assert(R.labels[id]:find "Human choice$", R.labels[id])
      end
    end,
  },
  {
    "a tab that moves to another session keeps its names, also when the sessions cannot be listed",
    function()
      for _, fails in ipairs { false, true } do
        pinned()
        R.sessions.s2[2], R.sessions.s1 = R.sessions.s1[1], {}
        local call = rex.call
        rex.call = function(method, args)
          if method == "session.list" and fails then
            return nil, "timeout"
          end
          return call(method, args)
        end
        R.handlers.window_closed({}, { window_id = "w1" })
        R.handlers.block_closed({}, { block_id = "p1" })
        run(1)
        event "s2"
        assert(R.labels.w1:find "Pinned tab$", R.labels.w1)
        assert(R.labels.p1:find "Pinned pane$", R.labels.p1)
      end
    end,
  },
  {
    "a tab shows the agent topic that changed last, also after a restart or a move",
    function()
      start_rex()
      R.sessions = { s1 = { { id = "w1", panes = { "p1", "p2" } } }, s2 = {} }
      R.labels = { w1 = "Window 1", p1 = "shell", p2 = "shell" }
      R.process = { p1 = agent, p2 = vim.tbl_extend("force", agent, { pid = 8 }) }
      start_labels()
      run(1)
      R.labels.p2 = "Two"
      event()
      R.labels.p1 = "One"
      event()
      same("A - One", R.labels.w1)
      restart()
      event()
      same("A - One", R.labels.w1)
      R.sessions.s2[1], R.sessions.s1 = R.sessions.s1[1], {}
      for _, id in ipairs { "p1", "p2" } do
        R.handlers.block_closed({}, { block_id = id })
      end
      R.handlers.window_closed({}, { window_id = "w1" })
      run(1)
      event "s2"
      same("A - One", R.labels.w1)
      R.labels.p2 = "Two again"
      event "s2"
      same("A - Two again", R.labels.w1)
      R.sessions.s2 = {}
      R.handlers.block_closed({}, { block_id = "p1" })
      run(1)
      assert(not table.concat(vim.fn.readfile(R.state)):find('"p1"', 1, true), "still saved")
    end,
  },
  {
    "a state file from before the order of agent topics was saved is used as it is",
    function()
      pinned()
      local saved = vim.json.decode(table.concat(vim.fn.readfile(R.state)))
      saved.agents = nil
      vim.fn.writefile({ vim.json.encode(saved) }, R.state)
      restart()
      pins_hold()
      same(0, #R.log)
    end,
  },
  {
    "a floating pane with the focus does not name the tab",
    function()
      start_rex()
      R.sessions = { s1 = { { id = "w1", panes = { "p1" } } } }
      R.labels = { w1 = "Window 1", p1 = "shell", p2 = "Projects" }
      R.process = { p1 = shell "one", p2 = shell "board" }
      start_labels()
      run(1)
      R.sessions.s1[1].floating = "p2"
      event()
      same("A2 - Projects", R.labels.p2)
      same("A - one", R.labels.w1)
      R.sessions.s1[1].floating = nil
      R.process.p1 = shell "two"
      event()
      same("A - two", R.labels.w1)
    end,
  },
  {
    "a chosen name that looks like a prefix is kept whole, and the pane's own prefix is not doubled",
    function()
      pinned()
      for name, want in pairs {
        ["V2 - rollout"] = "A1 - V2 - rollout",
        ["Q4 - plan"] = "A1 - Q4 - plan",
        ["A1 - Fixed"] = "A1 - Fixed",
      } do
        R.labels.p1 = name
        event()
        same(want, R.labels.p1)
        restart()
        same(want, R.labels.p1)
      end
    end,
  },
  {
    "a directory name that Rex would refuse or trim still gives a label, and no chosen name",
    function()
      for _, dir in ipairs { "a\nb", "a\tb", "a\194\133b", "a b\194\160" } do
        start_rex()
        R.sessions = { s1 = { { id = "w1", panes = { "p1" } } } }
        R.labels, R.process = { w1 = "Window 1", p1 = "shell" }, { p1 = shell(dir) }
        start_labels()
        run(1)
        event()
        same("A1 - a b", R.labels.p1)
        same("A - a b", R.labels.w1)
        same(0, vim.fn.filereadable(R.state))
      end
    end,
  },
  {
    "the launch agent's log keeps an error across a restart, and does not grow without end",
    function()
      start_rex()
      local plist = here .. "/../../../Library/LaunchAgents/com.carlisia.rex-labels.plist"
      local json = vim.system({ "plutil", "-convert", "json", "-o", "-", plist }):wait()
      local argv = vim.json.decode(json.stdout).ProgramArguments
      local app = "/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app"
      local bin = R.dir .. app .. "/Contents/MacOS"
      vim.fn.mkdir(bin, "p")
      vim.fn.mkdir(R.dir .. "/Library/Logs", "p")
      local function launch(body)
        vim.fn.writefile({ "#!/bin/sh", body }, bin .. "/rex")
        vim.fn.setfperm(bin .. "/rex", "rwx------")
        vim.system(argv, { env = { HOME = R.dir } }):wait()
        return vim.fn.readfile(R.dir .. "/Library/Logs/rex-labels.log")
      end
      launch "echo boom >&2; exit 1"
      assert(table.concat(launch "echo listening"):find("boom", 1, true), "the error is gone")
      launch "seq 1 5000"
      local lines = launch "echo last"
      same("last", lines[#lines])
      assert(#lines < 1100, #lines .. " lines")
    end,
  },
}

local failed = 0
for _, test in ipairs(tests) do
  local ok, err = xpcall(test[2], debug.traceback)
  io.open = real_open
  failed = failed + (ok and 0 or 1)
  io.stdout:write(("%s %s\n%s"):format(ok and "ok  " or "FAIL", test[1], ok and "" or err .. "\n"))
end
os.exit(failed > 0 and 1 or 0)
