-- Rex key bindings, layered so that Neovim, cmux and Rex do not compete for a key:
--   plain ctrl, alt+arrows, alt+h/j/k/l   reach the program in the pane
--   alt+1..9                              tabs
--   alt+shift, ctrl+shift + h/j/k/l       focus and split panes
--   cmd combinations                      windows, tabs and panes

-- Application
rex.bind("shift+cmd+r", "client.config.reload")
rex.bind("cmd+0", "client.font.reset")
rex.bind("cmd+n", "client.window.new")
rex.bind("cmd+c", "pane.copy")
rex.bind("cmd+v", "pane.paste")

-- The terminal font. Rex keeps it in the app's preferences, out of reach while this file loads,
-- so run the action once on a new computer and after each change here.
rex.action{
  name = "apply_font",
  title = "Apply Font",
  run = function()
    rex.client.queue("client.setting.terminal.typography.font", { value = "Fira Code" })
    rex.client.queue("client.setting.terminal.typography.size", { value = 15 })
  end,
}

-- Tabs
rex.bind("cmd+r", "client.tab.rename")
rex.bind("shift+cmd+h", "client.tab.previous")
rex.bind("shift+cmd+l", "client.tab.next")
rex.bind("alt+cmd+left", "client.tab.previous")
rex.bind("alt+cmd+right", "client.tab.next")
rex.bind("shift+cmd+,", "client.tab.move", { direction = "backward" })
rex.bind("shift+cmd+.", "client.tab.move", { direction = "forward" })
rex.bind("shift+cmd+left", "client.tab.move", { direction = "backward" })
rex.bind("shift+cmd+right", "client.tab.move", { direction = "forward" })
rex.bind("alt+1", "client.tab.goto", { index = 1 })
rex.bind("alt+2", "client.tab.goto", { index = 2 })
rex.bind("alt+3", "client.tab.goto", { index = 3 })
rex.bind("alt+4", "client.tab.goto", { index = 4 })
rex.bind("alt+5", "client.tab.goto", { index = 5 })
rex.bind("alt+6", "client.tab.goto", { index = 6 })
rex.bind("alt+7", "client.tab.goto", { index = 7 })
rex.bind("alt+8", "client.tab.goto", { index = 8 })
rex.bind("alt+9", "client.tab.goto", { index = 9 })

-- cmd+j, then a letter, goes to the tab that labels.lua gave that letter. From the command
-- palette, which passes no letter, the action lists the tabs, also those past Z.
rex.action{
  name = "goto_tab_letter",
  title = "Go to Tab by Letter",
  args = { letter = "string?" },
  run = function(ctx, args)
    local view, err = rex.session.view{}
    if not view then error(err, 0) end
    local target
    if args.letter then
      local letter = args.letter:upper()
      for _, window in ipairs(view.windows) do
        if window.label:match("^(%u+) %- ") == letter then target = window.window_id end
      end
      if not target then error("no tab " .. letter, 0) end
    else
      local tabs = {}
      for _, window in ipairs(view.windows) do
        table.insert(tabs, { id = window.window_id, title = window.label })
      end
      local why, detail
      target, why, detail = rex.ui.pick{ title = "Go to Tab", items = tabs }
      if why == "cancelled" then return end
      if not target then error("cannot list the tabs: " .. (detail or why), 0) end
    end
    -- By ID, because client.tab.goto counts positions and the Activity view has its own.
    rex.client.queue("session.select", { session_id = view.session_id, window_id = target })
  end,
}
for letter in ("abcdefghijklmnopqrstuvwxyz"):gmatch(".") do
  rex.bind("cmd+j>" .. letter, "goto_tab_letter", { letter = letter })
  -- The same with cmd still down, which a quick hand does.
  rex.bind("cmd+j>cmd+" .. letter, "goto_tab_letter", { letter = letter })
end

-- Panes
rex.bind("ctrl+shift+l", "pane.split", { direction = "right" })
rex.bind("ctrl+shift+h", "pane.split", { direction = "left" })
rex.bind("ctrl+shift+k", "pane.split", { direction = "up" })
rex.bind("ctrl+shift+j", "pane.split", { direction = "down" })
rex.bind("alt+shift+l", "pane.focus", { direction = "right" })
rex.bind("alt+shift+h", "pane.focus", { direction = "left" })
rex.bind("alt+shift+k", "pane.focus", { direction = "up" })
rex.bind("alt+shift+j", "pane.focus", { direction = "down" })
-- Rex ships cmd+arrows as line start/end and prompt jumps; a bind only stacks on top of
-- those, so clear them first.
rex.unbind("cmd+left")
rex.unbind("cmd+right")
rex.unbind("cmd+up")
rex.unbind("cmd+down")
rex.bind("cmd+left", "pane.focus", { direction = "left" })
rex.bind("cmd+right", "pane.focus", { direction = "right" })
rex.bind("cmd+up", "pane.focus", { direction = "up" })
rex.bind("cmd+down", "pane.focus", { direction = "down" })
rex.bind("cmd+enter", "pane.zoom")
rex.bind("shift+cmd+f", "pane.new_floating")

-- Closing asks first only when a program is running, an idle agent included. The app itself
-- cannot tell: its "always" asks about bare shells too, and its "automatic" skips a program
-- that reports no status. So the setting rests on "always", and these keys have the server
-- close what is idle, which asks nothing. A close by mouse still asks every time.
--
-- A pane is idle at the prompt of its own shell: a login shell, with only `login` above it.
-- A pane that cannot be read counts as running.
local function is_idle(session_id, block_id)
  local info = rex.call("block.method", {
    session_id = session_id,
    block_id = block_id,
    method = "process",
  })
  local process = info and info.foreground
  if not process or not (process.argv0 or ""):match("^%-") then return false end
  for _, above in ipairs(info.ancestors or {}) do
    if above.name ~= "login" then return false end
  end
  return true
end

-- The tab that holds a pane, the IDs of its panes, and whether it is the session's only tab.
local function tab_of(ctx)
  local view = rex.session.view{ session_id = ctx.session_id }
  local windows = view and view.windows or {}
  for _, window in ipairs(windows) do
    local panes, found = {}, false
    for _, layer in ipairs(window.layers or {}) do
      for _, block in ipairs(layer.blocks or {}) do
        table.insert(panes, block.block_id)
        found = found or block.block_id == ctx.block_id
      end
    end
    if found then return window.window_id, panes, #windows == 1 end
  end
end

-- What a session does without tabs is a setting of the app, so its last tab closes there.
rex.action{
  name = "close_pane",
  title = "Close Pane, Asking If a Program Runs",
  run = function(ctx)
    local tab, panes, only_tab = tab_of(ctx)
    if not tab or (only_tab and #panes == 1) or not is_idle(ctx.session_id, ctx.block_id) then
      return rex.client.queue("client.close")
    end
    local ok, err = rex.call("block.close", {
      session_id = ctx.session_id,
      block_id = ctx.block_id,
      undoable = true,
    })
    if not ok then error(err, 0) end
  end,
}
rex.action{
  name = "close_tab",
  title = "Close Tab, Asking If a Program Runs",
  run = function(ctx)
    local tab, panes, only_tab = tab_of(ctx)
    local idle = tab ~= nil and not only_tab
    for _, id in ipairs(panes or {}) do idle = idle and is_idle(ctx.session_id, id) end
    if not idle then return rex.client.queue("client.tab.close") end
    local ok, err = rex.session.close_window{
      session_id = ctx.session_id,
      window_id = tab,
      undoable = true,
    }
    if not ok then error(err, 0) end
  end,
}
-- Rex's own binding of a key stays beside a new one until it is cleared.
rex.unbind("cmd+w")
rex.unbind("alt+cmd+w")
rex.bind("cmd+w", "close_pane")
rex.bind("alt+cmd+w", "close_tab")

-- The project board floats over the current tab. The key hides it, and brings it back as it
-- was.
rex.action{
  name = "proj_board",
  title = "Show or Hide the Project Board",
  run = function(ctx)
    -- The server's own PATH has neither proj nor the rex command that proj runs.
    local home = os.getenv("HOME")
    local server = home .. "/Library/Application Support/com.superlogical.rex/RexServer"
    local path = server .. "/Versions/Current/Rex Server.app/Contents/MacOS:" .. os.getenv("PATH")
    -- The board runs this when a session starts to need me, and it reaches my phone through
    -- ntfy. The topic's name is in a file of its own, since whoever knows it can read along.
    local notify = [[curl -fsS -H "Title: $PROJ_NOTIFY_NAME" ]]
      .. [[-d "$PROJ_NOTIFY_STATE: $PROJ_NOTIFY_TEXT" ]]
      .. [["https://ntfy.sh/$(cat ~/.local/share/proj/ntfy-topic)"]]
    local r, err = rex.exec(
      { home .. "/code/bin/proj", "board", "--float" },
      { env = { PATH = path, REX_BLOCK = ctx.block_id, PROJ_NOTIFY = notify }, timeout = 10 }
    )
    if not r then error(err, 0) end
    if r.timed_out then error("proj board did not answer in 10 seconds", 0) end
    if r.stderr:match("%S") and r.code ~= 0 then error(r.stderr, 0) end
    if r.code ~= 0 then error("proj board ended with " .. (r.signal or "exit code " .. r.code), 0) end
  end,
}
rex.bind("cmd+b", "proj_board")

-- Runs the tests of the project in a split. The split closes when they pass, and fills the tab
-- when they fail. An action has 30 seconds and cannot wait for a pane, so the split does this
-- by itself. Its arguments are the folder and the command.
local TESTS = "tests"
local run_tests = [[
  # Rex learns the folder from this, so that the key works in this pane too.
  printf '\033]7;file://%s%s\033\\' "$(hostname)" "$1"
  printf '%s\n%s\n\n' "$1" "$2"
  sh -c "$2"
  code=$?
  if [ $code -eq 0 ]; then
    printf '\n\033[32mpassed\033[0m\n'
    sleep 2
    rex do -e 'local ok, err = rex.call("block.close", { session_id = rex.session_id, block_id = rex.block_id })
      if not ok then error(err, 0) end'
    exit
  fi
  printf '\n\033[31mfailed with exit code %s\033[0m\a\n' "$code"
  # Zooming brings the tab of the pane forward, so it is left out while another tab is in use.
  rex do -e 'local view, err = rex.session.view{}
    if not view then error(err, 0) end
    for _, window in ipairs(view.windows) do
      for _, layer in ipairs(window.layers or {}) do
        for _, block in ipairs(layer.blocks or {}) do
          if block.block_id == rex.block_id and window.window_id == view.active_window_id then
            rex.session.zoom_block{ block_id = rex.block_id, zoom = true }
          end
        end
      end
    end'
  exit $code
]]

-- What runs the tests of a folder, by the first of these files that has them.
local RUNNERS = {
  { file = "Taskfile.yml", has = "\n  test:", cmd = "task test" },
  { file = "Taskfile.yaml", has = "\n  test:", cmd = "task test" },
  { file = "go.mod", has = "", cmd = "go test -race ./..." },
  { file = "package.json", has = '"test"%s*:', cmd = "npm test" },
  { file = "Makefile", has = "\ntest:", cmd = "make test" },
}

-- The closest folder with tests, from this one up to the home folder, and their command.
local function find_tests(start)
  local dir = start
  while dir ~= "" and dir ~= os.getenv("HOME") do
    for _, runner in ipairs(RUNNERS) do
      local file = io.open(dir .. "/" .. runner.file)
      if file then
        local text = "\n" .. (file:read("*a") or "")
        file:close()
        if text:find(runner.has) then return dir, runner.cmd end
      end
    end
    dir = dir:match("^(.*)/[^/]*$") or ""
  end
  error("no tests found in " .. start .. " or above it", 0)
end

-- The folder a pane is in: that of its program, or the last one it told of once that ended.
local function folder_of(ctx)
  local function ask(method)
    return rex.call("block.method", { session_id = ctx.session_id, block_id = ctx.block_id, method = method }) or {}
  end
  local program = ask("process").foreground
  if program and program.cwd then return program.cwd end
  local dir = (ask("pwd").pwd or ""):match("^file://[^/]*(/.*)$")
  if not dir then error("cannot tell which folder this pane is in", 0) end
  return (dir:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end))
end

rex.action{
  name = "run_tests",
  title = "Run Tests in a Split",
  args = { cmd = "string?" },
  run = function(ctx, args)
    local dir, cmd = folder_of(ctx), args.cmd
    if not cmd then dir, cmd = find_tests(dir) end

    -- The split of the last run makes way. labels.lua puts a prefix such as "A2 - " on it.
    local _, panes = tab_of(ctx)
    local old = {}
    for _, id in ipairs(panes or {}) do
      local info = rex.session.describe_block{ session_id = ctx.session_id, block_id = id }
      local label = info and info.block and info.block.label or ""
      if label:gsub("^%u+%d+ %- ", "") == TESTS then table.insert(old, id) end
    end

    local split, err = rex.session.new_split{
      session_id = ctx.session_id,
      anchor_id = ctx.block_id,
      direction = "horizontal",
      side = "after",
      focus = false,
      layout = rex.layout.block{
        flavor = "com.superlogical.terminal.shell",
        label = TESTS,
        options = {
          command = { "/bin/sh", "-c", run_tests, "sh", dir, cmd },
          cwd = dir,
          exit = { on_completion = false },
        },
      },
    }
    if not split then error(err, 0) end
    for _, id in ipairs(old) do
      local ok, why = rex.call("block.close", { session_id = ctx.session_id, block_id = id })
      if not ok then error(why, 0) end
    end
    return { block_id = split.block_ids[1] }
  end,
}
rex.bind("cmd+u", "run_tests")

-- Runs labels.lua again after a change to it, or for the first time. It answers once the script
-- is up, and otherwise fails with what the script said.
rex.action{
  name = "restart_labels",
  title = "Restart Tab Labels",
  run = function()
    local r, err = rex.exec({ "/bin/sh", "-c", [[
      agent=com.carlisia.rex-labels
      log="$HOME/Library/Logs/rex-labels.log"
      echo "restart $$" >>"$log"
      launchctl kickstart -k "gui/$(id -u)/$agent" 2>/dev/null ||
        launchctl bootstrap "gui/$(id -u)" "$HOME/Library/LaunchAgents/$agent.plist" || exit
      for _ in 1 2 3 4 5 6 7 8 9 10; do
        sleep 0.5
        # The script that is being replaced says "Error: interrupted" as it ends.
        said=$(awk -v mark="restart $$" 'seen; $0 == mark { seen = 1 }' "$log" |
          grep -vx "Error: interrupted")
        case $said in
          *"Ctrl-C to stop"*) exit 0 ;;
          *Error:*) echo "$said" | grep Error: >&2; exit 1 ;;
        esac
      done
      echo "the labels script did not start in 5 seconds; see $log" >&2
      exit 1
    ]] }, { timeout = 15 })
    if not r then error(err, 0) end
    if r.timed_out then error("launchctl did not answer in 15 seconds", 0) end
    if r.code ~= 0 then error((r.stderr:gsub("%s+$", "")), 0) end
  end,
}

-- Neovim maps Option+arrows to window focus, so the terminal must receive the real keys.
rex.unbind("alt+left")
rex.unbind("alt+right")

-- Programs that come back after a Rex server restart, besides those Rex resumes by itself.
rex.set("resume.trust.proj", { command = { "proj", "board" }, detect = true })
