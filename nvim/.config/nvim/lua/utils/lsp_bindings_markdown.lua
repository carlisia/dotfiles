local helper = require "utils.functions"

local M = {}

-- Turns the selection into a link to a new note, and writes the note. `Obsidian link_new`
-- only makes the link, and an id that is random never leads back to a title.
local function link_new_note()
  local selection = require("obsidian.api").get_visual_selection { strict = true }
  if not selection or #selection.lines ~= 1 then
    vim.notify("Select text on one line to link", vim.log.levels.WARN)
    return
  end
  local title = selection.selection
  local note = require("obsidian.note").create { id = title, aliases = { title } }
  note:write()
  local row, col = selection.csrow - 1, selection.cscol - 1
  vim.api.nvim_buf_set_text(0, row, col, row, col + #title, { note:format_link { label = title } })
end

--- Dashboards
M.notes_dashboards = {
  wf = {
    function()
      require "pickers.fleeting_notes"()
    end,
    "🌀 Fleeting notes",
  },
  wg = {
    function()
      require "pickers.gratitude"()
    end,
    "🌼 Gratitude logs",
  },
  wi = {
    function()
      require "pickers.inbox"()
    end,
    "📥 Inbox",
  },
}

-- An entry with mode = "x" acts on the selection, so it is mapped in Visual mode.
M.obsidian_workflows = {
  -- General note actions
  oae = { "<cmd>Obsidian extract_note<cr>", "Extract selection to new note", mode = "x" },
  oar = { "<cmd>Obsidian rename<cr>", "Rename note and update backlinks" },

  -- Daily note commands
  odt = { "<cmd>Obsidian today<cr>", "Open/create today's note" },
  odd = { "<cmd>Obsidian dailies<cr>", "List daily notes" },
  odm = { "<cmd>Obsidian tomorrow<cr>", "Open/create tomorrow's note" },
  ody = { "<cmd>Obsidian yesterday<cr>", "Open/create yesterday's note" },

  -- Links
  olh = { "<cmd>Obsidian follow_link hsplit<cr>", "Open link horizontal" },
  olv = { "<cmd>Obsidian follow_link vsplit<cr>", "Open link vertical" },

  olb = { "<cmd>Obsidian backlinks<cr>", "Show backlinks to current note" },
  oll = { "<cmd>Obsidian links<cr>", "List links in current buffer" },
  oln = { link_new_note, "New linked note from selection", mode = "x" },
  ols = { "<cmd>Obsidian link<cr>", "Link visual selection to note", mode = "x" },

  -- Template-related
  otc = { ":Obsidian template note<cr> :lua vim.cmd([[1,/^\\S/s/^\\n\\{1,}//]])<cr>", "Convert to note template" },
  oti = { "<cmd>Obsidian template<cr>", "Insert template" },
  otn = { "<cmd>Obsidian new_from_template<cr>", "New note from template" },

  -- Others
  of = { "<cmd>Obsidian follow_link<cr>", "Open link" },
  og = { "<cmd>Obsidian tags<cr>", "Show all tags in vault" },
  on = { ":CreateOrOpenNote ", "Create or open note" },
  op = { "<cmd>MarkdownPreview<cr>", "Preview on browser" },
  os = { "<cmd>Obsidian search<cr>", "Search/create note with picker" },
  ox = { "<cmd>Obsidian toggle_checkbox<cr>", "Toggle checkbox" },
}

M.images = {
  is = { helper.select_image, "Select an image to insert" },
  ip = { "<cmd>PasteImage<cr>", "Paste an image" },
  ir = { helper.rename_image_under_cursor, "Rename an image" },
  id = { helper.delete_image_under_cursor, "Delete an image" },
}

return M
