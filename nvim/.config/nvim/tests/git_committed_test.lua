local T = dofile(vim.fn.stdpath "config" .. "/tests/lib.lua")

T.run {
  {
    "a look-back that is no number of commits is refused aloud",
    function()
      local overlay = require "utils.git_committed"
      for _, answer in ipairs { "two", "0", "1.5" } do
        T.notes = {}
        overlay.set_depth(answer, true)
        assert(T.said(answer .. " is not a number of commits"), vim.inspect(T.notes))
        assert(not overlay._global)
      end
    end,
  },
}
