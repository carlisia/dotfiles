local T = dofile(vim.fn.stdpath "config" .. "/tests/lib.lua")

local vault = T.dir .. "/vault"
local images = require "utils.functions"

-- Opens a note holding text, with the cursor on the first match of at.
local function note(name, text, at)
  T.write(vault .. "/" .. name, text .. "\n")
  vim.cmd.edit(vault .. "/" .. name)
  vim.api.nvim_win_set_cursor(0, { 1, (text:find(at, 1, true)) })
end

local function rename_to(name)
  Snacks.input = function(_, done)
    done(name)
  end
  images.rename_image_under_cursor()
  T.wait(300)
end

T.run {
  {
    "deleting takes the image under the cursor, to the Trash",
    function()
      T.answer_yes()
      T.write(vault .. "/a.png", "A")
      T.write(vault .. "/b.png", "B")
      note("two.md", "![a](a.png) ![b](b.png)", "![b]")
      images.delete_image_under_cursor()
      T.wait(800)
      assert(T.read(vault .. "/a.png") == "A", "a.png is gone")
      assert(T.read(T.dir .. "/Trash/b.png") == "B", "b.png is not in the Trash")
    end,
  },
  {
    "deleting leaves a linked note alone",
    function()
      T.answer_yes()
      T.write(vault .. "/plan.md", "plan")
      note("link.md", "see [plan](plan.md)", "[plan]")
      images.delete_image_under_cursor()
      T.wait(800)
      assert(T.read(vault .. "/plan.md") == "plan")
      assert(T.said "No image")
    end,
  },
  {
    "a new name holding % keeps the link whole",
    function()
      T.write(vault .. "/pct.png", "P")
      note("pct.md", "![pct](pct.png)", "![")
      rename_to "50%1 done"
      assert(T.read(vault .. "/50%1 done.png") == "P", "not renamed")
      assert(T.lines():find("50%1 done", 1, true), T.lines())
    end,
  },
  {
    "an image that another note uses keeps its name",
    function()
      T.write(vault .. "/shared.png", "S")
      T.write(vault .. "/other.md", "![shared](shared.png)\n")
      note("mine.md", "![shared](shared.png)", "![")
      rename_to "renamed"
      assert(T.read(vault .. "/shared.png") == "S")
      assert(T.said "other.md", "the other note is not named")
    end,
  },
  {
    "an image keeps its name when the note cannot be saved",
    function()
      T.write(vault .. "/ro.png", "R")
      note("ro.md", "![ro](ro.png)", "![")
      vim.uv.fs_chmod(vault .. "/ro.md", 256)
      vim.bo.readonly = true
      pcall(rename_to, "renamed-ro")
      assert(T.read(vault .. "/ro.png") == "R", "the image was renamed")
      assert(T.lines():find("(ro.png)", 1, true), T.lines())
      assert(T.said "cannot be saved")
    end,
  },
}
