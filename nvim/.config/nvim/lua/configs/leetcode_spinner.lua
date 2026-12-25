-- leetcode.nvim's progress notices, one window each. A notice repeats many times a second and
-- learns its id from the first time it is shown; while a download blocks Neovim nothing is
-- shown, so every repeat becomes a notice of its own. Here the id is there from the start.

local M = {}

local count = 0

--- Ends a notice with a failure, which stays longer than a success and in the history.
function M.fail(spinner, message)
  spinner.lvl = vim.log.levels.ERROR
  spinner:error(message, { timeout = 6000, history = true, hide_from_history = false })
end

function M.setup()
  require "configs.leetcode_extend"("notices", {
    function()
      local Spinner = require "leetcode.logger.spinner"
      local start = assert(Spinner.start)
      function Spinner:start(...)
        local spinner = start(self, ...)
        count = count + 1
        spinner.opts.id = "leetcode_spinner_" .. count
        return spinner
      end
    end,
  })
end

return M
