-- The problem list narrows by words typed in its prompt: easy, medium or hard, and todo, tried
-- or solved, next to any part of a name. configs.telescope matches them against the tags that
-- follow a tab in the text of an entry.

local M = {}

local words = { ac = "solved", notac = "tried" }

local function tag_entries()
  local picker = require "leetcode.picker.question"
  local ordinal = assert(picker.ordinal)
  function picker.ordinal(item)
    return ("%s\t%s %s"):format(ordinal(item), item.difficulty:lower(), words[item.status] or "todo")
  end
end

local function name_words_in_title()
  local picker = require "leetcode.picker"
  local question = assert(picker.question)
  function picker.question(...)
    question(...)
    local open = require("telescope.actions.state").get_current_picker(vim.api.nvim_get_current_buf())
    if open then
      open.prompt_border:change_title "Problems (also type: easy medium hard, todo tried solved)"
    end
  end
end

function M.setup()
  require "configs.leetcode_extend"("problem list", { tag_entries, name_words_in_title })
end

return M
