local M = {}

-- Preview text: the whole description, then the code the snippet expands to. Built in
-- win, the window being edited, because the error snippets read the function around its
-- cursor to write their return line.
local function preview_text(snip, win, ft)
  local code = vim.api.nvim_win_call(win, function()
    return snip:get_docstring()
  end)
  -- Fenced, because Markdown reads the [string] of map[string]int as a link and hides
  -- its brackets.
  local lines = vim.list_extend({ "```" }, snip.dscr)
  vim.list_extend(lines, { "```", "", "```" .. ft })
  vim.list_extend(lines, vim.split(table.concat(code, "\n"), "\n"))
  lines[#lines + 1] = "```"
  return table.concat(lines, "\n")
end

-- Score to add to a match, by where the query was found: the whole trigger, the start of
-- the trigger, the first line of the description, or only further down, which adds 0.
-- The steps exceed any score the matcher gives.
local function rank(query, item)
  local trigger = item.trigger:lower()
  if trigger == query then
    return 30000
  end
  if vim.startswith(trigger, query) then
    return 20000
  end
  local headline = trigger .. " " .. item.desc:lower()
  for word in query:gmatch "%S+" do
    if not headline:find(word, 1, true) then
      return 0
    end
  end
  return 10000
end

-- Expands snip in win at the cursor pos (1-based row, 0-based column). From Normal mode
-- on a line with text, it expands on a new line below.
local function expand(snip, win, pos, inserting)
  vim.api.nvim_set_current_win(win)
  vim.api.nvim_win_set_cursor(win, pos)
  local blank = vim.api.nvim_get_current_line():match "^%s*$" ~= nil
  vim.api.nvim_create_autocmd("InsertEnter", {
    once = true,
    callback = vim.schedule_wrap(function()
      require("luasnip").snip_expand(snip)
    end),
  })
  if inserting then
    vim.cmd(pos[2] >= #vim.api.nvim_get_current_line() and "startinsert!" or "startinsert")
  else
    vim.api.nvim_feedkeys(blank and "A" or "o", "n", false)
  end
end

-- Lists the snippets for the buffer's filetype, searchable by trigger and by any word of
-- the description, and expands the one picked. Closing it without a pick resumes Insert
-- mode when it was opened from there.
function M.open()
  local win = vim.api.nvim_get_current_win()
  local pos = vim.api.nvim_win_get_cursor(win)
  local inserting = vim.api.nvim_get_mode().mode:sub(1, 1) == "i"
  local ls = require "luasnip"

  local items, width = {}, 0
  for _, ft in ipairs(require("luasnip.util.util").get_snippet_filetypes()) do
    for _, snip in ipairs(ls.get_snippets(ft, { type = "snippets" })) do
      if not snip.hidden then
        width = math.max(width, #snip.trigger)
        items[#items + 1] = {
          text = snip.trigger .. " " .. table.concat(snip.dscr, " "),
          trigger = snip.trigger,
          -- The trigger has its own column, so a description that opens with it drops it.
          desc = (snip.dscr[1] or ""):gsub("^" .. vim.pesc(snip.trigger) .. " ", ""),
          snip = snip,
          ft = ft,
        }
      end
    end
  end

  local picked = false
  Snacks.picker {
    title = "Snippets",
    items = items,
    -- Match words as typed: fuzzy matching over whole descriptions hits nearly all.
    matcher = {
      fuzzy = false,
      on_match = function(matcher, item)
        if item.score > 0 then
          item.score = item.score + rank(vim.trim(matcher.pattern):lower(), item)
        end
      end,
    },
    -- One snippet expands per pick, so <Tab> moves instead of marking rows.
    win = {
      input = {
        keys = {
          ["<Tab>"] = { "list_down", mode = { "i", "n" } },
          ["<S-Tab>"] = { "list_up", mode = { "i", "n" } },
        },
      },
      list = {
        keys = {
          ["<Tab>"] = "list_down",
          ["<S-Tab>"] = "list_up",
        },
      },
      preview = { wo = { wrap = true, linebreak = true } },
    },
    format = function(item)
      return {
        { ("%-" .. width + 2 .. "s"):format(item.trigger), "SnacksPickerLabel" },
        { item.desc },
      }
    end,
    preview = function(ctx)
      local item = ctx.item
      item.preview = item.preview or { text = preview_text(item.snip, win, item.ft), ft = "markdown", loc = false }
      return Snacks.picker.preview.preview(ctx)
    end,
    confirm = function(picker, item)
      if not item then
        return
      end
      picked = true
      picker:close()
      vim.schedule(function()
        expand(item.snip, win, pos, inserting)
      end)
    end,
    on_close = function()
      if picked or not inserting then
        return
      end
      vim.schedule(function()
        if vim.api.nvim_win_is_valid(win) then
          vim.api.nvim_set_current_win(win)
          vim.api.nvim_win_set_cursor(win, pos)
          vim.cmd(pos[2] >= #vim.api.nvim_get_current_line() and "startinsert!" or "startinsert")
        end
      end)
    end,
  }
end

return M
