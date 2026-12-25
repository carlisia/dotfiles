-- Once a problem is open the menu goes back to its first page, so its keys do the same each time
-- the menu is shown, and its Resume button names the problem just opened.

local M = {}

function M.setup()
  table.insert(require("leetcode.config").user.hooks.question_enter, function()
    if require("leetcode.config").auth.is_signed_in then
      require("leetcode.command").set_menu_page "menu"
    end
  end)
end

return M
