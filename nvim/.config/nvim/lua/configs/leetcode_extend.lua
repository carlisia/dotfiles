-- Changes leetcode.nvim's own modules. They load only once the plugin has started, and it can
-- start more than once, so each change runs at the first start. One that fails, as after a
-- plugin update that moved what it changes, leaves that part as the plugin ships it.

---@param name string what is extended, for the warning
---@param changes function[]
return function(name, changes)
  local extended = false
  table.insert(require("leetcode.config").user.hooks.enter, function()
    if extended then
      return
    end
    extended = true
    for _, change in ipairs(changes) do
      local ok, err = pcall(change)
      if not ok then
        vim.notify(("leetcode %s not extended: %s"):format(name, err), vim.log.levels.WARN)
      end
    end
  end)
end
