-- What the searches of snacks.picker do on top of its own: text is found as it was typed, and
-- its hits keep their order.

local M = {}

-- The signs a regular expression gives a meaning to. A lone "." matches itself anyway.
local SIGNS = "[%^$|?*+()%[%]{}\\]"

--- The search to give rg, which finds the text as it was typed as well as what it means as a
--- regular expression. Text that is no regular expression, such as "Charge(", is only text.
---@param search string
---@return string
function M.as_typed(search)
  local text, args = search:match "^(.-)(%s+%-%-.*)$" -- "text -- -g *.md" has arguments for rg
  text = vim.trim(text or search)
  if not text:find(SIGNS) then
    return search
  end
  local plain = text:gsub("[%^$|?*+()%[%]{}\\.]", "\\%0")
  local valid = vim.system({ "rg", "--quiet", "--", text, "/dev/null" }):wait().code ~= 2
  return (valid and ("(?:%s)|%s"):format(text, plain) or plain) .. (args or "")
end

--- The finder of a live search for text.
function M.finder(opts, ctx)
  if opts.regex ~= false then
    local filter = ctx.filter:clone()
    filter.search = M.as_typed(filter.search)
    ctx = setmetatable({ filter = filter }, { __index = ctx })
  end
  return require("snacks.picker.source.grep").grep(opts, ctx)
end

--- The options that give hits an order of their own: by file, then by line. rg reports files in
--- whatever order it is done with them, and a list opened again has to look as it was left.
M.in_order = {
  sort = { fields = { "score:desc", "file", "idx" } },
  matcher = { sort_empty = true, frecency = false },
}

--- Opens the chosen hits, and makes their text the last search, so that n goes on from there.
--- With no hits the picker stays, with what was typed.
function M.open(picker, item, action)
  if not item then
    vim.notify("Nothing found", vim.log.levels.WARN)
    return
  end
  Snacks.picker.util.resolve(item)
  local text = vim.trim((Snacks.picker.util.parse(picker.input.filter.search)))
  local line = item.line or ""
  if item.end_pos and not line:lower():find(text:lower(), 1, true) then
    text = line:sub(item.pos[2] + 1, item.end_pos[2])
  end
  if text ~= "" then
    local word = vim.list_contains(picker.opts.args or {}, "--word-regexp")
    text = vim.fn.escape(text, "\\")
    vim.fn.setreg("/", "\\V" .. (word and "\\<" .. text .. "\\>" or text))
    vim.schedule(function()
      vim.o.hlsearch = true
    end)
  end
  require("snacks.picker.actions").jump(picker, item, action)
end

--- Opens the chosen todo comments, and makes the kinds in the list the last search, so that n
--- goes on to the next one.
function M.open_todo(picker, item, action)
  local kinds = picker.input.filter.search:match "%(([%u|]+)%)"
  M.open(picker, item, action)
  if item and kinds then
    vim.fn.setreg("/", [[\v\C<(]] .. kinds .. [[)(\([^)]*\))?:]])
  end
end

return M
