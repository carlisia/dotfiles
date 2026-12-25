-- leetcode.nvim's Question Info window, which holds the hints:
--
-- * It opens with the hints listed and the cursor on the first one. Each hint stays closed
--   until it is asked for.
-- * Tab opens the hint under the cursor, or the next one. The bottom border names the keys.
-- * A hint shows all of its lines, and long ones wrap every time the window is opened.

local M = {}

local function list_hints()
  local Info = require "leetcode-ui.popup.info"
  local hints_node, mount = assert(Info.hints_node), assert(Info.mount)

  function Info:hints_node()
    local node = hints_node(self)
    node:expand()
    return node
  end

  function Info:mount()
    mount(self)
    if #self.hints > 0 then
      vim.api.nvim_win_set_cursor(self.winid, { 2, 0 })
    end
    return self
  end
end

local function whole_hints()
  local Info = require "leetcode-ui.popup.info"
  local Line = require "leetcode-ui.lines"
  local Node = require("nui.tree").Node
  local Parser = require "leetcode.parser"
  local hints_node = assert(Info.hints_node)

  local function nodes(html)
    local lines = Parser:parse((html:gsub("<br%s*/?>", "\n"))):lines()
    local found = {}
    for _, line in ipairs(lines) do
      local blank = vim.trim(line:content()) == ""
      if not (blank and #found == 0) then
        local text = Line()
        text:append(blank and "" or "  ")
        text:append(line)
        found[#found + 1] = Node { text = text }
      end
    end
    return found
  end

  function Info:hints_node()
    local node = hints_node(self)
    for i, hint in ipairs(node.__children or {}) do
      hint.__children = nodes(self.hints[i])
    end
    return node
  end
end

local function keep_wrap()
  local Info = require "leetcode-ui.popup.info"
  local show = assert(Info.show)

  function Info:show()
    show(self)
    vim.wo[self.winid].wrap = true
  end
end

local function is_hint(row)
  return vim.fn.getline(row):match "^%s+%S+ %d+/%d+$" ~= nil
end

local function next_hint()
  local row = vim.fn.line "."
  local closed = is_hint(row) and (is_hint(row + 1) or vim.trim(vim.fn.getline(row + 1)) == "")
  while not closed do
    row = row + 1
    if row > vim.fn.line "$" then
      return
    end
    closed = is_hint(row) and (is_hint(row + 1) or vim.trim(vim.fn.getline(row + 1)) == "")
  end
  vim.api.nvim_win_set_cursor(0, { row, 0 })
  vim.fn.maparg("<CR>", "n", false, true).callback()
end

local function keys()
  local Info = require "leetcode-ui.popup.info"
  local mount = assert(Info.mount)

  function Info:mount()
    mount(self)
    self:map("n", "<Esc>", function()
      self:hide()
    end)
    self:map("n", "<Tab>", next_hint)
    local label = #self.hints > 0 and " (Tab) Next hint  (Enter) Toggle  (q) Close " or " (q) Close "
    self.border:set_text("bottom", label, "center")
    return self
  end
end

function M.setup()
  require "configs.leetcode_extend"("question info", { list_hints, whole_hints, keep_wrap, keys })
end

return M
