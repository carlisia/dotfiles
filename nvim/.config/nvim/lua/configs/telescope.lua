-- Telescope serves the pickers of leetcode.nvim. Its keys match the snacks pickers used
-- everywhere else: one Esc closes, and Ctrl-u clears what was typed. Enter waits for the search
-- to catch up with what was typed, so it opens a result of that text and not of an earlier one.

local M = {}

local wait_ms = 3000

--- Takes the words of prompt that are tags out of it.
---@param prompt string
---@param tags string separated by spaces
---@param known table<string, boolean>
---@return string|nil rest nil when a word is a tag that tags lacks
local function without_tags(prompt, tags, known)
  local rest = {}
  for word in prompt:gmatch "%S+" do
    if not known[word:lower()] then
      rest[#rest + 1] = word
    elseif not (" " .. tags .. " "):find(" " .. word:lower() .. " ", 1, true) then
      return nil
    end
  end
  return table.concat(rest, " ")
end

local known = { easy = true, medium = true, hard = true, todo = true, tried = true, solved = true }

-- The default sorter, with two additions. A number finds the entry with that number first:
-- "217" is problem 217 before 2170. And an entry whose text ends in a tab and tags is kept only
-- when it has every tag typed as a word, unless the text itself holds what was typed.
local function sorter_for(opts)
  local sorter = require("telescope.sorters").get_fzy_sorter(opts)
  local score, highlight = sorter.scoring_function, sorter.highlighter
  -- Entries that fail are not tried again as more is typed. One that fails "eas" may pass "easy",
  -- so none is dropped while the word being typed can still become a tag.
  sorter.start = function(self, prompt)
    local word = prompt:match("%S*$"):lower()
    self.discard = word == ""
      or known[word]
      or not vim.iter(vim.tbl_keys(known)):any(function(tag)
        return vim.startswith(tag, word)
      end)
  end
  sorter.scoring_function = function(self, prompt, line, ...)
    local text, tags = line:match "^(.-)\t(.*)$"
    if text then
      line = text
      if not text:lower():find(prompt:lower(), 1, true) then
        prompt = without_tags(prompt, tags, known)
        if not prompt then
          return -1
        elseif prompt == "" then
          return 1
        end
      end
    end
    local number = prompt:match "^(%d+)%.?$"
    if number and vim.startswith(line, number .. ".") then
      return 0
    end
    return score(self, prompt, line, ...)
  end
  sorter.highlighter = function(self, prompt, display)
    prompt = without_tags(prompt, table.concat(vim.tbl_keys(known), " "), known)
    return prompt ~= "" and highlight(self, prompt, display) or {}
  end
  sorter.finish = function(self, prompt)
    self.found_for = prompt
  end
  return sorter
end

local function choose(prompt_bufnr)
  local picker = require("telescope.actions.state").get_current_picker(prompt_bufnr)
  vim.wait(wait_ms, function()
    return picker.sorter.found_for == picker:_get_prompt()
  end, 5)
  require("telescope.actions").select_default(prompt_bufnr)
end

M.opts = {
  defaults = {
    generic_sorter = sorter_for,
    mappings = {
      i = { ["<Esc>"] = "close", ["<C-u>"] = false, ["<CR>"] = choose },
    },
  },
}

return M
