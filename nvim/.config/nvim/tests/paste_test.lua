local T = dofile(vim.fn.stdpath "config" .. "/tests/lib.lua")

-- img-clip loads on BufEnter and replaces vim.paste.
local function paste(text)
  vim.cmd "edit! paste.md"
  T.wait(500)
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { "" })
  vim.paste({ text }, -1)
  T.wait(200)
end

T.run {
  {
    "no part of a pasted URL or path runs as a command",
    function()
      for _, text in ipairs {
        "https://example.com/x';echo ran>$TEST_DIR/ran;'y",
        "/tmp/x';echo ran>$TEST_DIR/ran;'y.png",
      } do
        pcall(paste, text)
        assert(not T.read(T.dir .. "/ran"), "ran a command from " .. text)
        assert(T.lines() == text, T.lines())
      end
    end,
  },
  {
    "asking a URL's host what it holds has a time limit",
    function()
      paste "https://example.com/some/page"
      local calls = T.read(T.dir .. "/curl.calls") or ""
      assert(calls:find("--max-time 2 ", 1, true), "curl was called with: " .. calls)
      assert(T.lines() == "https://example.com/some/page", T.lines())
    end,
  },
}
