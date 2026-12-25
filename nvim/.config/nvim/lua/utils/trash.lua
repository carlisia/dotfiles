local M = {}

-- Moves path to the system Trash. on_done gets nil once the file is there, else the reason
-- it is not, in which case the file is still where it was.
---@param path string
---@param on_done fun(err: string?)
function M.put(path, on_done)
  local ok, err = pcall(vim.system, { "trash", path }, { text = true }, function(res)
    vim.schedule(function()
      if res.code == 0 then
        on_done(nil)
      else
        on_done(vim.trim(res.stderr or "") ~= "" and vim.trim(res.stderr) or ("trash exited with " .. res.code))
      end
    end)
  end)
  if not ok then
    on_done(tostring(err))
  end
end

return M
