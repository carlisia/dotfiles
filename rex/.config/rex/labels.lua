-- Labels tabs "A - topic" and panes "A1 - topic" in every session.
-- Rex sends no events to init.lua, so this runs as its own process, kept alive by
-- the com.carlisia.rex-labels launch agent: rex do --all labels.lua
--
-- Letters and numbers follow creation order and stay with a tab or pane for life.
--
-- A label this script did not write is a topic somebody chose: a rename in the app, `rex
-- window rename`, or an agent's prompt hook through `rex block rename`. It keeps that topic.
-- A blank name hands the label back to this script. A topic chosen while an agent runs in
-- the pane lasts until that agent exits.

local TERMINAL = "com.superlogical.terminal"
local STATE_DIR = (os.getenv("XDG_STATE_HOME") or os.getenv("HOME") .. "/.local/state") .. "/rex"
local STATE_FILE = STATE_DIR .. "/labels.json"
local DELAY = 0.5 -- long enough that a quick `ls` never reaches the label
local MAX_LABEL = 128 -- Rex rejects a longer one
local MAX_TABS = 64 -- Rex's own limit; it tells the prefix "B - " from a name like "CI - "

local SHELLS = { fish = true, zsh = true, bash = true, sh = true, login = true }
local AGENTS = { claude = true, codex = true, opencode = true, amp = true, gemini = true }

-- Chosen topics by ID: tabs[id] = topic, panes[id] = { topic =, pid = of the agent, if any }
local chosen = { tabs = {}, panes = {} }
local agent_topics = {} -- pane ID -> { topic =, seq = } as last seen, to find the newest
local seq = 0

local slots = {} -- tab ID -> letter index; pane ID -> { tab =, slot = }
local written = {} -- ID -> the label this script last gave it

local function load_state()
  local file = io.open(STATE_FILE)
  if not file then return end
  local saved = rex.json.decode(file:read("*a"))
  file:close()
  if saved then
    chosen.tabs = saved.tabs or {}
    chosen.panes = saved.panes or {}
  end
end

local function save_state()
  local file, err = io.open(STATE_FILE, "w")
  if not file then return rex.log("error", err) end
  file:write(rex.json.encode(chosen, { indent = true }), "\n")
  file:close()
end

local function letters(n)
  local s = ""
  while n > 0 do
    s = string.char(65 + (n - 1) % 26) .. s
    n = math.floor((n - 1) / 26)
  end
  return s
end

local function letter_index(s)
  local n = 0
  for c in s:gmatch(".") do n = n * 26 + c:byte() - 64 end
  return n
end

-- Fills in items[i].slot for the items without one: the slot after the highest in use, or
-- past `wrap` the lowest free one. Of two items on one slot, the older keeps it.
local function assign_slots(items, wrap)
  table.sort(items, function(a, b) return a.id < b.id end) -- Rex IDs sort by creation time
  local used, highest = {}, 0
  for _, item in ipairs(items) do
    if item.slot and used[item.slot] then item.slot = nil end
    if item.slot then
      used[item.slot] = true
      highest = math.max(highest, item.slot)
    end
  end
  for _, item in ipairs(items) do
    if not item.slot then
      local slot = highest + 1
      if slot > wrap then
        slot = 1
        while used[slot] do slot = slot + 1 end
      end
      item.slot = slot
      used[slot] = true
      highest = math.max(highest, slot)
    end
  end
end

-- Cuts by bytes, which never exceeds a limit in characters, and never inside a character.
local function fit(label)
  if #label > MAX_LABEL then
    label = label:sub(1, MAX_LABEL + 1):gsub("[\192-\255]?[\128-\191]*.$", "")
  end
  return (label:gsub("%s+$", ""))
end

-- A title without the status glyph that agents animate in front of it.
local function clean(title)
  return ((title or ""):gsub("^[\128-\255]+%s+", ""):gsub("%c", " "):gsub("^%s+", ""))
end

local function command_name(process)
  local word = (process.argv0 or ""):match("^%-?(%S+)") or process.name or ""
  return word:match("([^/]+)$") or word
end

local function directory(process, home)
  if not process.cwd then return nil end
  if process.cwd == home then return "~" end
  return process.cwd:match("([^/]+)/?$") or "/"
end

-- The topic a pane reports by itself, and the agent process in its foreground, if any.
local function own_topic(session_id, block_id)
  local function ask(method)
    return rex.call("block.method", {
      session_id = session_id,
      block_id = block_id,
      method = method,
    })
  end
  local info = ask("process")
  local process = info and info.foreground
  if not process then return nil end

  local dir = directory(process, info.home)
  if SHELLS[process.name] then return dir or process.name end

  local name = command_name(process)
  local plain = dir and (name .. " " .. dir) or name
  if not AGENTS[process.name] then return plain end

  local title = ask("title")
  local text = title and title.owner and title.owner.pid == process.pid and clean(title.title)
  if not text or text == "" or text == "Claude Code" then text = plain end
  return text, process
end

local function is_default_block_label(block)
  return block.label == ""
    or block.label == block.flavor:match("([^.]+)$")
    or block.label:match("^Block %x+$") ~= nil
end

local function refresh(session_id)
  local view = rex.session.view{ session_id = session_id }
  if not view then return end -- the session closed while this was pending
  local dirty = false

  local tabs = {}
  for _, window in ipairs(view.windows or {}) do
    local tab = { id = window.window_id, label = window.label, focus = window.focused_block_id, panes = {} }
    local letter, topic = window.label:match("^(%u%u?) %-%s*(.*)$")
    local index = letter and letter_index(letter)
    if index and index > MAX_TABS then index = nil end
    tab.slot = slots[tab.id] or index
    if window.label:match("^Window %x+$") then
      if chosen.tabs[tab.id] then chosen.tabs[tab.id], dirty = nil, true end
    elseif index and (written[tab.id] or window.label) == window.label then
      tab.shown = topic
    else
      if index ~= tab.slot or not index then topic = window.label end
      chosen.tabs[tab.id], dirty = topic ~= "" and topic or nil, true
    end
    for _, layer in ipairs(window.layers or {}) do
      for _, block in ipairs(layer.blocks or {}) do
        if block.creator_name == TERMINAL then
          table.insert(tab.panes, { id = block.block_id, label = block.label, block = block })
        end
      end
    end
    table.insert(tabs, tab)
  end
  assign_slots(tabs, 26)
  for _, tab in ipairs(tabs) do slots[tab.id] = tab.slot end

  for _, tab in ipairs(tabs) do
    local letter = letters(tab.slot)
    local newest, focused

    for _, pane in ipairs(tab.panes) do
      local own, agent = own_topic(session_id, pane.id)
      local owner, number, topic = pane.label:match("^(%u%u?)(%d+) %-%s*(.*)$")
      local known = slots[pane.id]
      if known then
        if known.tab == tab.id then pane.slot = known.slot end
      elseif owner == letter then
        pane.slot = tonumber(number)
      end
      if is_default_block_label(pane.block) then
        if chosen.panes[pane.id] then chosen.panes[pane.id], dirty = nil, true end
      elseif not owner or (written[pane.id] or pane.label) ~= pane.label then
        topic = topic or pane.label
        chosen.panes[pane.id] = topic ~= "" and { topic = topic, pid = agent and agent.pid } or nil
        dirty = true
      end

      local pick = chosen.panes[pane.id]
      if pick and pick.pid and not (agent and agent.pid == pick.pid) then
        chosen.panes[pane.id], pick, dirty = nil, nil, true
      end
      pane.topic = pick and pick.topic or own

      if agent and pane.topic then
        local last = agent_topics[pane.id]
        if not last or last.topic ~= pane.topic then
          seq = seq + 1
          last = { topic = pane.topic, seq = seq }
          agent_topics[pane.id] = last
        end
        if not newest or last.seq > newest.seq then newest = last end
      else
        agent_topics[pane.id] = nil
      end
      if pane.id == tab.focus then focused = pane.topic end
    end

    assign_slots(tab.panes, 99)
    for _, pane in ipairs(tab.panes) do
      slots[pane.id] = { tab = tab.id, slot = pane.slot }
      if pane.topic then
        local label = fit(letter .. pane.slot .. " - " .. pane.topic)
        if label ~= pane.label then
          local _, err = rex.session.set_block_label{
            session_id = session_id, block_id = pane.id, label = label,
          }
          if err then rex.log("warn", err) end
        end
        written[pane.id] = label
      end
    end

    -- An agent's topic says more than the shell beside it, so focus decides only without one.
    local topic = chosen.tabs[tab.id] or (newest and newest.topic) or focused or tab.shown
    if topic then
      local label = fit(letter .. " - " .. topic)
      if label ~= tab.label then
        local _, err = rex.session.set_window_label{
          session_id = session_id, window_id = tab.id, label = label,
        }
        if err then rex.log("warn", err) end
      end
      written[tab.id] = label
    end
  end

  if dirty then save_state() end
end

-- One refresh per session per DELAY. Later events join the pending one instead of pushing it
-- back, so a busy pane cannot hold up the labels.
local pending = {}
local function schedule(session_id)
  if not session_id or pending[session_id] then return end
  pending[session_id] = rex.after(DELAY, function()
    pending[session_id] = nil
    refresh(session_id)
  end)
end

local function on_change(ctx) schedule(ctx.session_id) end
rex.on("session_view_changed", on_change)
rex.on("terminal.process_changed", on_change)
rex.on("terminal.pwd_changed", on_change)

local titles = {}
rex.on("terminal.title_changed", function(ctx, ev)
  local title = clean(ev.title)
  if titles[ctx.block_id] == title then return end
  titles[ctx.block_id] = title
  schedule(ctx.session_id)
end)

rex.on("session_created", function(_, ev) schedule(ev.session.session_id) end)

rex.on("block_closed", function(_, ev)
  titles[ev.block_id], agent_topics[ev.block_id] = nil, nil
  slots[ev.block_id], written[ev.block_id] = nil, nil
  if chosen.panes[ev.block_id] then
    chosen.panes[ev.block_id] = nil
    save_state()
  end
end)

rex.on("window_closed", function(_, ev)
  slots[ev.window_id], written[ev.window_id] = nil, nil
  if chosen.tabs[ev.window_id] then
    chosen.tabs[ev.window_id] = nil
    save_state()
  end
end)

rex.exec{ "/bin/mkdir", "-p", STATE_DIR }
load_state()
for _, session in ipairs((rex.call("session.list") or {}).sessions or {}) do
  schedule(session.session_id)
end
