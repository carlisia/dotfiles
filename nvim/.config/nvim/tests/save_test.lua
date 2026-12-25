local T = dofile(vim.fn.stdpath "config" .. "/tests/lib.lua")

-- A write limit stands in for a full disk: past it, each write fails and the editor lives on.
local limited = [[trap '' XFSZ; ulimit -f %d; exec nvim --headless -i NONE -n %s -c '%s' 2>&1]]

T.run {
  {
    "a :w that runs out of disk leaves the whole old file",
    function()
      local file = T.dir .. "/work/big.txt"
      local old = ("a"):rep(20000) .. "\n"
      T.write(file, old)
      -- The default backupskip covers temporary folders, where this file is.
      local out = T.child(
        limited:format(
          100,
          file,
          [[lua vim.defer_fn(function()
            vim.o.backupskip = ""
            vim.api.nvim_buf_set_lines(0, 0, -1, false, { ("b"):rep(200000) })
            local ok = pcall(vim.cmd, "write")
            io.stdout:write(ok and "saved" or "refused")
            vim.cmd "qa!"
          end, 1500)]]
        ),
        "full"
      ).stdout
      assert(out:find "refused", "the write limit did not hold: " .. out)
      local now = T.read(file) or ""
      assert(now == old, #now .. " bytes of another content")
    end,
  },
  {
    "a theme change that cannot be saved leaves chadrc whole",
    function()
      local file = vim.fn.stdpath "config" .. "/lua/chadrc.lua"
      local old = T.read(file)
      T.child(
        limited:format(
          0,
          "",
          [[lua vim.defer_fn(function() pcall(require("utils.theme").toggle); vim.cmd "qa!" end, 1500)]]
        ),
        "theme"
      )
      assert(T.read(file) == old, #(T.read(file) or "") .. " bytes left of " .. #old)
    end,
  },
  {
    "a theme change is saved",
    function()
      local file = vim.fn.stdpath "config" .. "/lua/chadrc.lua"
      local old = T.read(file)
      require("utils.theme").toggle()
      local new = T.read(file)
      assert(new ~= old and loadstring(new), "chadrc.lua is unchanged or broken")
      assert(not vim.uv.fs_stat(file .. ".tmp"))
    end,
  },
}
