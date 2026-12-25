-- Telescope serves the pickers of leetcode.nvim. Its keys match the snacks pickers used
-- everywhere else: one Esc closes, and Ctrl-u clears what was typed.

local M = {}

-- The default sorter, except that a number finds the entry with that number first: "217" is
-- problem 217 before 2170.
local function number_first_sorter(opts)
  local sorter = require("telescope.sorters").get_fzy_sorter(opts)
  local score = sorter.scoring_function
  sorter.scoring_function = function(self, prompt, line, ...)
    if prompt:match "^%d+$" and vim.startswith(line, prompt .. ".") then
      return 0
    end
    return score(self, prompt, line, ...)
  end
  return sorter
end

M.opts = {
  defaults = {
    generic_sorter = number_first_sorter,
    mappings = {
      i = { ["<Esc>"] = "close", ["<C-u>"] = false },
    },
  },
}

return M
