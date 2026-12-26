-- The list of keys: what a search looks at, what a row shows, and which keys are left out.

local M = {}

--- Reads the keys of the file at hand, also when the list has the focus and keys of its own.
function M.finder(opts, ctx)
  return vim.api.nvim_buf_call(ctx.filter.current_buf, function()
    return require("snacks.picker.source.vim").keymaps(opts)
  end)
end

--- What a key runs, for the ones with no description or with a command that adds to it.
local function command(map)
  return vim.trim(((map.rhs or ""):gsub("<[Cc][Mm][Dd]>", ""):gsub("<[Cc][Rr]>", "")))
end

-- Whether a key of the file at hand takes this one's place, so that it does nothing there.
local function replaced(map, ctx)
  if map.buffer ~= 0 then
    return false
  end
  local mode = map.mode:sub(1, 1)
  ctx.meta.own = ctx.meta.own or {}
  if not ctx.meta.own[mode] then
    ctx.meta.own[mode] = {}
    for _, own in ipairs(vim.api.nvim_buf_get_keymap(ctx.filter.current_buf, mode)) do
      ctx.meta.own[mode][own.lhs] = true
    end
  end
  return ctx.meta.own[mode][map.lhs] or false
end

--- A search looks at what the row shows, and not at the file that defines the key. Left out are
--- the keys that do nothing here, those that only say what they need, and those that mini.clue
--- maps to show its window.
function M.transform(item, ctx)
  local map = item.item
  local desc = map.desc or ""
  if vim.startswith(desc, "Query keys after") or vim.startswith(desc, "Needs ") or replaced(map, ctx) then
    return false
  end
  item.key = Snacks.util.normkey(map.lhs)
  item.about = vim.trim(desc .. "  " .. command(map))
  item.text = item.key .. " " .. item.about
  return item
end

--- A row: the mode, the key, what it does, and what it runs.
function M.format(item)
  local desc = item.item.desc or ""
  return {
    { item.mode, "SnacksPickerKeymapMode" },
    { " " },
    { Snacks.picker.util.align(item.key, 11), "SnacksPickerKeymapLhs" },
    { " " },
    { desc },
    { item.about:sub(#desc + 1), "SnacksPickerComment" },
  }
end

-- The keys that a search may spell, the likeliest last: "c-s" is <C-S>, "bs" is <leader>bs before
-- it is <BS>, and ">bs" is a key that the list shows as <Space>bs.
local function spelled(search)
  search = search:gsub("[Cc]trl%-", "c-"):gsub("[Aa]lt%-", "a-")
  local keys = {}
  for rank, key in ipairs { "<" .. search .. ">", "<leader>" .. search:gsub("^>", ""), search } do
    keys[Snacks.util.normkey(key)] = rank
  end
  return keys
end

--- A search that is a key puts that key first.
M.matcher = {
  on_match = function(matcher, item)
    if matcher.spelled_for ~= matcher.pattern then
      matcher.spelled_for, matcher.spelled = matcher.pattern, spelled(matcher.pattern)
    end
    local rank = matcher.spelled[item.key]
    if rank then -- of its meanings in several modes, the one of normal mode is first
      item.score = item.score + 10000 * rank + (item.mode:find "n" and 5000 or 0)
    end
  end,
}

--- Writes a key in the search as the list does: <leader>b and \b become <Space>b and <Bslash>b.
function M.as_listed(_, filter)
  filter.pattern = filter.pattern:gsub("^[Cc]trl%-", "c-"):gsub("^[Aa]lt%-", "m-")
  if filter.pattern:find "[<\\]" then
    filter.pattern = Snacks.util.normkey(filter.pattern)
  end
end

local NAMES = { i = "insert", c = "command-line", t = "terminal", o = "operator-pending", s = "select" }

--- Presses the chosen key, in normal mode. A key of another mode would do something else there,
--- so it is only named; with nothing chosen the list stays, with what was typed.
function M.press(picker, item)
  if not item then
    vim.notify("Nothing found", vim.log.levels.WARN)
  elseif not item.mode:find "[n ]" then
    vim.notify(("%s works in %s mode"):format(item.key, NAMES[item.mode] or "visual"), vim.log.levels.WARN)
  else
    picker:norm(function()
      picker:close()
      vim.api.nvim_input(item.item.lhs)
    end)
  end
end

return M
