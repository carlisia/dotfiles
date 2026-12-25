local T = dofile(vim.fn.stdpath "config" .. "/tests/lib.lua")

T.run {
  {
    "a file that cannot be trashed keeps its buffer and unsaved text",
    function()
      T.answer_yes()
      T.write(T.dir .. "/trash-fails", "")
      T.write(T.dir .. "/work/plan.md", "saved\n")
      vim.cmd.edit(T.dir .. "/work/plan.md")
      vim.api.nvim_buf_set_lines(0, -1, -1, false, { "unsaved" })
      T.keys "<leader>fd"
      T.wait(1000)
      assert(T.lines() == "saved\nunsaved", T.lines())
      assert(T.said "Could not trash" and T.said "couldn't be moved" and not T.said "Moved to trash")
      vim.uv.fs_unlink(T.dir .. "/trash-fails")
      T.keys "<leader>fd"
      T.wait(1000)
      assert(T.read(T.dir .. "/Trash/plan.md") == "saved\n" and T.said "Moved to trash")
    end,
  },
}
