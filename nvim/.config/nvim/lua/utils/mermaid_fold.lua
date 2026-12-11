-- Fold the source of each ```mermaid block in a markdown buffer, so only the diagram
-- snacks.image draws for it shows. The fold covers the block's body; both fences stay
-- visible, since snacks.image hangs the image on one of them: the closing fence when
-- the source fits the window, the opening fence when a line of it wraps. Every other
-- fold is MarkdownFold()'s, from g.markdown_folding: one per heading.
--
-- The folds start closed when the buffer is shown in a window. zo opens one to edit
-- the source, zc closes it again.

local M = {}

-- Mermaid blocks of a buffer, as { start = fence line, stop = closing fence line },
-- cached per changedtick: the fold expression runs once per line.
local cache = {} ---@type table<integer, { tick: integer, blocks: { start: integer, stop: integer }[] }>

local function blocks(buf)
  local tick = vim.api.nvim_buf_get_changedtick(buf)
  local c = cache[buf]
  if c and c.tick == tick then
    return c.blocks
  end
  local found, start = {}, nil
  for i, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
    if not start and line:match "^```mermaid%s*$" then
      start = i
    elseif start and line:match "^```%s*$" then
      if i > start + 1 then
        found[#found + 1] = { start = start, stop = i }
      end
      start = nil
    end
  end
  cache[buf] = { tick = tick, blocks = found }
  return found
end

-- The level of the heading a line sits under, as MarkdownFold() counts it: the number
-- of leading #. 0 above the first heading.
local function heading_level(buf, lnum)
  for i = lnum, 1, -1 do
    local hashes = vim.api.nvim_buf_get_lines(buf, i - 1, i, false)[1]:match "^(#+) "
    if hashes then
      return #hashes
    end
  end
  return 0
end

-- The fold expression: a block's body is one fold, a level below its heading's;
-- every other line is left to MarkdownFold().
function M.foldexpr()
  local buf, lnum = vim.api.nvim_get_current_buf(), vim.v.lnum
  for _, b in ipairs(blocks(buf)) do
    if lnum > b.start and lnum < b.stop then
      local level = heading_level(buf, b.start) + 1
      if lnum == b.start + 1 then
        return ">" .. level
      elseif lnum == b.stop - 1 then
        return "<" .. level
      end
      return tostring(level)
    elseif lnum == b.stop then
      -- Back to the heading's level, which "=" from MarkdownFold() would not give after
      -- a one-line body.
      return tostring(heading_level(buf, b.start))
    end
  end
  return vim.fn.MarkdownFold()
end

-- Close every block's fold in win, which shows buf.
function M.close(win, buf)
  vim.api.nvim_win_call(win, function()
    if vim.wo.foldmethod ~= "expr" then
      return
    end
    for _, b in ipairs(blocks(buf)) do
      if vim.fn.foldclosed(b.start + 1) == -1 then
        vim.cmd((b.start + 1) .. "foldclose")
      end
    end
  end)
end

_G.MermaidFoldExpr = M.foldexpr

local group = vim.api.nvim_create_augroup("mermaid_fold", { clear = true })

-- After the markdown ftplugin, which sets foldexpr=MarkdownFold() when
-- g.markdown_folding is set.
vim.api.nvim_create_autocmd("FileType", {
  group = group,
  pattern = "markdown",
  callback = function()
    if vim.api.nvim_get_option_value("foldexpr", { scope = "local" }) == "MarkdownFold()" then
      vim.api.nvim_set_option_value("foldexpr", "v:lua.MermaidFoldExpr()", { scope = "local" })
    end
  end,
})

-- Fold in each window a markdown buffer has just entered, which need not be the current
-- one: mini.files opens a file in its target window and keeps focus in the explorer.
-- w:mermaid_folded names the buffer a window last showed, so a window that already
-- showed it keeps the folds its user set.
vim.api.nvim_create_autocmd("BufWinEnter", {
  group = group,
  callback = function(ev)
    vim.schedule(function()
      if not vim.api.nvim_buf_is_valid(ev.buf) then
        return
      end
      for _, win in ipairs(vim.fn.win_findbuf(ev.buf)) do
        if vim.w[win].mermaid_folded ~= ev.buf then
          vim.w[win].mermaid_folded = ev.buf
          if vim.bo[ev.buf].filetype == "markdown" then
            M.close(win, ev.buf)
          end
        end
      end
    end)
  end,
})

vim.api.nvim_create_autocmd("BufWipeout", {
  group = group,
  callback = function(ev)
    cache[ev.buf] = nil
  end,
})

return M
