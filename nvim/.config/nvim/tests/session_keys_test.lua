local T = dofile(vim.fn.stdpath "config" .. "/tests/lib.lua")
local keys = require "utils.session_keys"
local dir, store = vim.fn.resolve(T.dir) .. "/work", vim.fs.normalize(MiniSessions.config.directory)
for _, file in ipairs { "one.txt", "two.txt" } do
  T.write(dir .. "/" .. file, "text\n")
end

-- Answers each question with the entry that starts with the next of answers.
local function answer(...)
  local answers = { ... }
  T.asked = {}
  vim.ui.select = function(items, opts, choose)
    T.asked[#T.asked + 1] = opts.prompt
    local wanted = table.remove(answers, 1)
    for _, item in ipairs(items) do
      local shown = opts.format_item and opts.format_item(item) or item
      if wanted and vim.startswith(shown, wanted) then
        return choose(item)
      end
    end
    choose(nil)
  end
end

local function name(text)
  vim.fn.input = function()
    return text
  end
end

local function work(file)
  vim.cmd "silent! %bwipeout!"
  vim.v.this_session = ""
  vim.fn.chdir(dir)
  vim.cmd.edit(file)
end

local function open_session()
  return vim.fs.basename(vim.v.this_session)
end

T.run {
  {
    "a name in use is replaced only after a yes, and a slash becomes a dash",
    function()
      work "one.txt"
      name "work"
      keys.add()
      local first = assert(T.read(store .. "/work"), "no session was written")
      vim.cmd.edit "two.txt"
      answer "No"
      keys.add()
      assert(T.asked[1]:find "already exists" and T.read(store .. "/work") == first)
      answer "Yes"
      keys.add()
      assert(T.read(store .. "/work"):find "two.txt")
      name "web/shop"
      keys.add()
      assert(T.read(store .. "/web-shop"), "the slash name was not saved")
    end,
  },
  {
    "update writes the open session without asking, and asks when none is open",
    function()
      work "one.txt"
      name "other"
      keys.add()
      vim.cmd.edit "two.txt"
      answer()
      keys.update()
      assert(#T.asked == 0 and T.read(store .. "/other"):find "two.txt")
      work "one.txt"
      local before = T.read(store .. "/other")
      answer("other", "No")
      keys.update()
      assert(#T.asked == 2 and T.read(store .. "/other") == before)
    end,
  },
  {
    "unsaved text is named, kept on a no and saved on a yes",
    function()
      work "one.txt"
      name "here"
      keys.add()
      vim.api.nvim_buf_set_lines(0, 0, -1, false, { "draft" })
      answer("other", "No")
      keys.select()
      assert(T.asked[2]:find "one.txt" and open_session() == "here", T.asked[2])
      answer("other", "Yes")
      keys.select()
      assert(open_session() == "other" and T.read(dir .. "/one.txt") == "draft\n", open_session())
      keys.latest()
      assert(open_session() == "here", open_session())
    end,
  },
  {
    "a running terminal command is named before it is stopped",
    function()
      vim.cmd "split | terminal sleep 60"
      T.wait(300)
      answer("other", "No")
      keys.select()
      assert(T.asked[2]:find("Stop sleep 60", 1, true) and open_session() == "here", T.asked[2])
      vim.bo.filetype = "snacks_dashboard"
      answer "other"
      keys.select()
      assert(#T.asked == 1 and open_session() == "other", "it asked about a picture of the dashboard")
      keys.latest()
    end,
  },
  {
    "a session whose folder is gone is not opened, and stays as it was",
    function()
      local text = T.read(store .. "/other"):gsub("\ncd [^\n]+", "\ncd " .. T.dir .. "/nowhere")
      T.write(store .. "/moved", text)
      answer "moved"
      keys.select()
      assert(T.said "is gone" and open_session() == "here" and T.read(store .. "/moved") == text)
    end,
  },
  {
    "a deleted session is in the Trash, the open one too, and quitting does not write it again",
    function()
      answer "here"
      keys.delete()
      T.wait(2000, function()
        return T.said "Moved to the Trash"
      end)
      assert(T.read(T.dir .. "/Trash/here") and not T.read(store .. "/here"))
      assert(vim.v.this_session == "", vim.v.this_session)
      T.write(T.dir .. "/trash-fails", "")
      answer "other"
      keys.delete()
      T.wait(2000, function()
        return T.said "Could not trash"
      end)
      assert(T.read(store .. "/other"))
    end,
  },
}
