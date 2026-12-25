-- Labels tabs "A - topic" and panes "A1 - topic" in every session.
-- Rex sends no events to init.lua, so this runs as its own process, kept alive by
-- the com.carlisia.rex-labels launch agent: rex do --all labels.lua
--
-- Letters and numbers follow creation order and stay with a tab or pane for life.
--
-- A label this script did not write is a topic somebody chose: a rename in the app, `rex
-- window rename`, or an agent's prompt hook through `rex block rename`. It keeps that topic.
-- A blank name hands the label back to this script. A topic chosen while an agent runs in
-- the pane shows whenever that agent is in the foreground, and ends with it.

local TERMINAL = "com.superlogical.terminal"
local STATE_DIR = (os.getenv("XDG_STATE_HOME") or os.getenv("HOME") .. "/.local/state") .. "/rex"
local STATE_FILE = STATE_DIR .. "/labels.json"
local DELAY = 0.5 -- long enough that a quick `ls` never reaches the label
local MAX_LABEL = 128 -- Rex rejects a longer one
local MAX_RETRIES = 5 -- of a refresh that could not finish, each after twice the wait
local MAX_TABS = 64 -- Rex's own limit; it tells the prefix "B - " from a name like "CI - "

local SHELLS = { fish = true, zsh = true, bash = true, sh = true, login = true }
local AGENTS = { claude = true, codex = true, opencode = true, amp = true, gemini = true }

-- Chosen topics by ID: tabs[id] = topic, panes[id] = { topic =, pid = of the agent, if any }
-- agents[id] = { topic =, seq = }, chosen or not, as last seen: the highest seq is the newest.
local chosen = { tabs = {}, panes = {}, agents = {} }
local seq = 0

local slots = {} -- tab ID -> letter index; pane ID -> { tab =, slot = }
-- ID -> set of labels that are this script's own: the last one it gave, and any since whose
-- write reported an error, because such a write may have landed all the same.
local written = {}

local function ours(id, label) return not written[id] or written[id][label] == true end

local unsaved = false -- whether `chosen` holds something that the state file does not

-- Writes a new file and moves it into place, so that a crash or a full disk leaves the old one.
local function save_state()
  unsaved = true
  local fresh = STATE_FILE .. ".new"
  local file, err = io.open(fresh, "w")
  local ok = file ~= nil
  if file then
    ok, err = file:write(rex.json.encode(chosen, { indent = true }), "\n")
    local closed, close_err = file:close()
    if ok and not closed then ok, err = false, close_err end
    if ok then ok, err = os.rename(fresh, STATE_FILE) end
  end
  if not ok then return rex.log("error", "chosen topics are not saved: " .. tostring(err)) end
  unsaved = false
end

-- Moves a state file that cannot be used out of the way of the next save.
local function set_aside(why)
  local kept = STATE_FILE .. ".damaged-" .. os.time()
  local ok, err = os.rename(STATE_FILE, kept)
  rex.log("error", ("%s: %s. %s"):format(STATE_FILE, why, ok and "Kept as " .. kept or err))
end

local function is_pane_topic(value)
  return type(value) == "table"
    and type(value.topic) == "string"
    and (value.pid == nil or type(value.pid) == "number")
end

local function is_agent_topic(value)
  return type(value) == "table" and type(value.topic) == "string" and type(value.seq) == "number"
end

local function load_state()
  local file, err = io.open(STATE_FILE)
  if not file then
    -- By its text, because Rex gives every failure the same error number.
    if not err:lower():find("no such file", 1, true) then set_aside(err) end
    return
  end
  local saved, why = rex.json.decode(file:read("*a") or "")
  file:close()
  if type(saved) ~= "table" or type(saved.tabs) ~= "table" or type(saved.panes) ~= "table" then
    return set_aside(why or "does not hold tabs and panes")
  end
  local dropped = 0
  for id, topic in pairs(saved.tabs) do
    if type(topic) == "string" then chosen.tabs[id] = topic else dropped = dropped + 1 end
  end
  for id, value in pairs(saved.panes) do
    if is_pane_topic(value) then chosen.panes[id] = value else dropped = dropped + 1 end
  end
  -- A file without them only loses the order, so it is not damaged.
  for id, value in pairs(type(saved.agents) == "table" and saved.agents or {}) do
    if is_agent_topic(value) then
      chosen.agents[id], seq = value, math.max(seq, value.seq)
    end
  end
  if dropped > 0 then
    set_aside(dropped .. " damaged topics, the rest are in use")
    save_state()
  end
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

-- Rex refuses control characters in a label and trims every kind of Unicode space from its end,
-- so each of those becomes a plain space. The byte sequences are their UTF-8 forms.
local function plain_spaces(text)
  text = text:gsub("%c", " "):gsub("\194[\128-\160]", " "):gsub("\225\154\128", " ")
  text = text:gsub("\226\128[\128-\138\168\169\175]", " "):gsub("\226\129\159", " ")
  return (text:gsub("\227\128\128", " "))
end

-- Cuts by bytes, which never exceeds a limit in characters, and never inside a character.
local function fit(label)
  label = plain_spaces(label)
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

-- The topic a pane reports by itself, and the agent process in its foreground, if any. The
-- third result is an error, when Rex could not say what runs there.
local function own_topic(session_id, block_id)
  local function ask(method)
    return rex.call("block.method", {
      session_id = session_id,
      block_id = block_id,
      method = method,
    })
  end
  local info, err = ask("process")
  if not info then return nil, nil, err or "no answer" end
  local process = info.foreground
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

-- The labels of a session's tabs and panes by ID, as they are now.
local function labels_now(session_id)
  local view, err = rex.session.view{ session_id = session_id }
  if not view then return nil, err end
  local labels = {}
  for _, window in ipairs(view.windows or {}) do
    labels[window.window_id] = window.label
    for _, layer in ipairs(window.layers or {}) do
      for _, block in ipairs(layer.blocks or {}) do labels[block.block_id] = block.label end
    end
  end
  return labels
end

-- Replaces the label `old` of a tab or pane by calling `set`. Returns an error if it could not.
-- It looks again first: a name that somebody gave since `old` was read is not to be lost.
local function relabel(session_id, id, old, label, set)
  if label == old then
    written[id] = { [label] = true }
    return nil
  end
  local now, err = labels_now(session_id)
  if not now then return err end
  if now[id] ~= old then return "renamed or closed meanwhile" end
  local done
  done, err = set(label)
  if done then
    written[id] = { [label] = true }
    return nil
  end
  written[id] = written[id] or { [old] = true }
  written[id][label] = true
  return err or "no answer"
end

-- Labels one session. Returns an error if something was left undone.
local function refresh(session_id)
  local view, trouble = rex.session.view{ session_id = session_id }
  if not view then
    trouble = tostring(trouble)
    if trouble:find("session_not_found", 1, true) then return nil end -- closed while this was pending
    return trouble
  end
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
    elseif index and ours(tab.id, window.label) then
      tab.shown = topic
    else
      if index ~= tab.slot or not index then topic = window.label end
      chosen.tabs[tab.id], dirty = topic ~= "" and topic or nil, true
    end
    for _, layer in ipairs(window.layers or {}) do
      for _, block in ipairs(layer.blocks or {}) do
        if block.block_id == tab.focus then tab.floating = layer.kind == "floating" end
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
    local newest

    for _, pane in ipairs(tab.panes) do
      local own, agent, unknown = own_topic(session_id, pane.id)
      local owner, number, topic = pane.label:match("^(%u%u?)(%d+) %-%s*(.*)$")
      local known = slots[pane.id]
      if known then
        if known.tab == tab.id then pane.slot = known.slot end
      elseif owner == letter then
        pane.slot = tonumber(number)
      end
      if unknown then
        -- Without the process, a new name cannot be tied to its agent: the retry reads it.
        tab.unsure, trouble = true, unknown
      elseif is_default_block_label(pane.block) then
        if chosen.panes[pane.id] then chosen.panes[pane.id], dirty = nil, true end
      elseif not owner or not ours(pane.id, pane.label) then
        -- Only this pane's own prefix is not part of the name: "V2 - rollout" is one whole.
        local tab_slot = known and slots[known.tab]
        local own_prefix = tab_slot and owner == letters(tab_slot) and tonumber(number) == known.slot
        if known and not own_prefix then topic = nil end
        topic = topic or pane.label
        chosen.panes[pane.id] = topic ~= "" and { topic = topic, pid = agent and agent.pid } or nil
        dirty = true
      end

      local pick = chosen.panes[pane.id]
      if pick and pick.pid and not (agent and agent.pid == pick.pid) then
        -- A suspended agent comes back, so only another agent in its place ends the topic.
        if agent then chosen.panes[pane.id], dirty = nil, true end
        pick = nil
      end
      if not unknown then pane.topic = pick and pick.topic or own end

      if agent and pane.topic then
        local last = chosen.agents[pane.id]
        if not last or last.topic ~= pane.topic then
          seq = seq + 1
          last = { topic = pane.topic, seq = seq }
          chosen.agents[pane.id], dirty = last, true
        end
        if not newest or last.seq > newest.seq then newest = last end
      elseif not unknown and chosen.agents[pane.id] then
        chosen.agents[pane.id], dirty = nil, true
      end
      if pane.id == tab.focus then tab.focused_topic = pane.topic end
    end
    tab.newest_topic = newest and newest.topic
    assign_slots(tab.panes, 99)
  end

  -- Before any label is written: a chosen name in a label of this script's own form no longer
  -- shows that somebody chose it.
  if dirty or unsaved then save_state() end

  for _, tab in ipairs(tabs) do
    local letter = letters(tab.slot)
    for _, pane in ipairs(tab.panes) do
      slots[pane.id] = { tab = tab.id, slot = pane.slot }
      if pane.topic then
        local label = fit(letter .. pane.slot .. " - " .. pane.topic)
        trouble = relabel(session_id, pane.id, pane.label, label, function(new)
          return rex.session.set_block_label{ session_id = session_id, block_id = pane.id, label = new }
        end) or trouble
      end
    end

    -- An agent's topic says more than the shell beside it, so focus decides only without one.
    -- A floating pane is a visitor: the tab keeps its topic while one has the focus.
    local topic = chosen.tabs[tab.id]
    if not topic and not tab.unsure then
      topic = tab.newest_topic or tab.floating and tab.shown or tab.focused_topic
    end
    topic = topic or tab.shown
    if topic then
      local label = fit(letter .. " - " .. topic)
      trouble = relabel(session_id, tab.id, tab.label, label, function(new)
        return rex.session.set_window_label{ session_id = session_id, window_id = tab.id, label = new }
      end) or trouble
    end
  end

  return trouble
end

-- One refresh per session per DELAY. Later events join the pending one instead of pushing it
-- back, so a busy pane cannot hold up the labels.
local pending = {}
local failures = {} -- session ID -> refreshes in a row that left something undone
local function schedule(session_id)
  if not session_id or pending[session_id] then return end
  pending[session_id] = rex.after(DELAY, function()
    pending[session_id] = nil
    local trouble = refresh(session_id)
    if not trouble then
      failures[session_id] = nil
      return
    end
    local n = (failures[session_id] or 0) + 1
    failures[session_id] = n
    if n <= MAX_RETRIES then
      rex.after(DELAY * 2 ^ (n - 1), function() schedule(session_id) end)
    else
      rex.log("warn", ("labels of %s may be out of date: %s"):format(session_id, trouble))
    end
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

-- A tab that moves to another session closes in the one it leaves. So the topics of what closed
-- are forgotten only once every session has been searched for it.
local closed = {}
local function forget_closed()
  local list = rex.call("session.list")
  if not list or not list.sessions then return end -- they stay in `closed` for the next time
  local open = {}
  for _, session in ipairs(list.sessions) do
    local labels = labels_now(session.session_id)
    if not labels then return end
    for id in pairs(labels) do open[id] = true end
  end
  local dirty = false
  for id in pairs(closed) do
    if not open[id] then
      chosen.tabs[id], chosen.panes[id], chosen.agents[id], dirty = nil, nil, nil, true
    end
  end
  closed = {}
  if dirty then save_state() end
end

local forgetting
local function on_closed(id)
  slots[id], written[id] = nil, nil
  if not chosen.tabs[id] and not chosen.panes[id] and not chosen.agents[id] then return end
  closed[id] = true
  forgetting = forgetting or rex.after(DELAY, function()
    forgetting = nil
    forget_closed()
  end)
end

rex.on("block_closed", function(_, ev)
  titles[ev.block_id] = nil
  on_closed(ev.block_id)
end)
rex.on("window_closed", function(_, ev) on_closed(ev.window_id) end)

rex.exec{ "/bin/mkdir", "-p", STATE_DIR }
load_state()
for _, session in ipairs((rex.call("session.list") or {}).sessions or {}) do
  schedule(session.session_id)
end
