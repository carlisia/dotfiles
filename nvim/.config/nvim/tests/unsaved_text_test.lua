local T = dofile(vim.fn.stdpath "config" .. "/tests/lib.lua")
local unsaved = require "utils.unsaved_text"
local file, count = "", 0

-- Leaves the swap files of Neovims that were killed with the texts unsaved: .swp, .swo, ...
local function killed(...)
  vim.cmd "silent! %bwipeout!"
  count = count + 1
  file = ("%s/work/%d/notes.txt"):format(vim.fn.resolve(T.dir), count)
  vim.fn.delete(vim.o.directory:gsub("//$", ""), "rf")
  vim.fn.mkdir((vim.o.directory:gsub("//$", "")), "p")
  T.write(file, "saved\n")
  local code = [[
    vim.o.directory = %q
    vim.api.nvim_create_autocmd("SwapExists", { command = "let v:swapchoice = 'e'" })
    vim.cmd.edit(%q)
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { %q })
    vim.cmd "silent preserve"
    vim.uv.kill(vim.uv.os_getpid(), "sigkill")
  ]]
  local script = T.dir .. "/killed.lua"
  for _, text in ipairs { ... } do
    T.write(script, code:format(vim.o.directory, file, text))
    vim.system({ vim.v.progpath, "--clean", "-i", "NONE", "--headless", "-c", "luafile " .. script }):wait(10000)
  end
end

-- Opens the file as a person does, and answers each question with the entry that starts so.
local function open(...)
  local answers = { ... }
  T.asked = {}
  vim.ui.select = function(items, opts, choose)
    T.asked[#T.asked + 1] = opts.prompt
    local wanted = table.remove(answers, 1) or "Not now"
    for _, item in ipairs(items) do
      if vim.startswith(opts.format_item(item), wanted) then
        return choose(item)
      end
    end
  end
  local group = vim.api.nvim_create_augroup("TestSwap", {})
  vim.api.nvim_create_autocmd("SwapExists", { group = group, command = "let v:swapchoice = 'e'" })
  vim.cmd.edit(file)
  unsaved.check(vim.api.nvim_get_current_buf())
end

local function swaps()
  local own = vim.fs.basename(vim.fn.swapname "%")
  local names = {}
  for name in vim.fs.dir((vim.o.directory:gsub("//$", ""))) do
    names[#names + 1] = name ~= own and name:sub(-3) or nil
  end
  table.sort(names)
  return table.concat(names, " ")
end

T.run {
  {
    "the text of a second Neovim that was killed is offered, and put back",
    function()
      killed("first", "second")
      vim.fn.delete(vim.fn.glob(vim.o.directory:gsub("//$", "") .. "/*.swp"))
      assert(swaps() == "swo", swaps())
      open "Put it in"
      T.wait(5000, function()
        return #T.asked == 1
      end)
      assert(#T.asked == 1 and T.asked[1]:find "notes.txt has unsaved text", vim.inspect(T.asked))
      assert(T.lines() == "second" and T.read(file) == "saved\n", T.lines())
      vim.cmd "silent write"
      T.wait(3000, function()
        return swaps() == ""
      end)
      assert(swaps() == "" and T.read(file) == "second\n", swaps())
    end,
  },
  {
    "two texts are offered one after the other, and only the one that is saved is thrown away",
    function()
      killed("first", "second")
      open("Put it in", "Put it in")
      T.wait(5000, function()
        return #T.asked == 2
      end)
      assert(#T.asked == 2, #T.asked)
      vim.cmd "silent write"
      T.wait(1500)
      assert(#swaps() == 3, swaps())
    end,
  },
  {
    "not now puts off every text of the file, and keeps them",
    function()
      killed("first", "second")
      open "Not now"
      T.wait(5000, function()
        return #T.asked == 1
      end)
      T.wait(1500)
      assert(#T.asked == 1 and swaps() == "swo swp", #T.asked .. " asked, left: " .. swaps())
    end,
  },
  {
    "text over a month old is kept without a question once the file has changed, and newer text is asked about",
    function()
      for days, asked in pairs { [31] = 0, [29] = 1 } do
        killed "mine"
        local left = os.time() - days * 24 * 60 * 60
        vim.uv.fs_utime(vim.fn.glob(vim.o.directory:gsub("//$", "") .. "/*.swp"), left, left)
        open()
        T.wait(2000)
        assert(#T.asked == asked and swaps() == "swp", ("%d days: %d asked, left: %s"):format(days, #T.asked, swaps()))
      end
    end,
  },
  {
    "text that is in the file already is not asked about",
    function()
      killed "saved"
      open()
      T.wait(3000, function()
        return swaps() == ""
      end)
      assert(#T.asked == 0 and swaps() == "", vim.inspect(T.asked) .. swaps())
    end,
  },
  {
    "the text is still offered when another program has the dead Neovim's process number",
    function()
      killed "mine"
      local path = vim.fn.glob(vim.o.directory:gsub("//$", "") .. "/*.swp")
      local job = vim.system { "sleep", "30" }
      local data, pid = T.read(path), job.pid
      local bytes = string.char(pid % 256, math.floor(pid / 256) % 256, math.floor(pid / 65536) % 256, 0)
      T.write(path, data:sub(1, 24) .. bytes .. data:sub(29))
      open()
      T.wait(3000, function()
        return #T.asked == 1
      end)
      job:kill(9)
      assert(#T.asked == 1, #T.asked)
    end,
  },
  {
    "comparing shows both texts and changes neither",
    function()
      killed "mine"
      open "Compare"
      T.wait(3000, function()
        return #T.asked == 1
      end)
      assert(T.lines() == "saved" and vim.wo.diff and #swaps() == 3, T.lines())
      vim.cmd "wincmd l"
      assert(T.lines() == "mine" and vim.wo.diff and vim.bo.buftype == "nofile", T.lines())
      vim.cmd "silent! only | diffoff"
    end,
  },
  {
    "a swap file that was deleted while the file is open is made again, with the unsaved text",
    function()
      killed()
      vim.cmd.edit(file)
      vim.api.nvim_buf_set_lines(0, 0, -1, false, { "mine" })
      vim.cmd "silent preserve"
      vim.fn.delete(vim.fn.swapname "%")
      vim.api.nvim_exec_autocmds("CursorHold", {})
      vim.cmd "silent preserve"
      local path, text = vim.fn.swapname "%", nil
      assert(vim.uv.fs_stat(path), "no swap file")
      unsaved.read(path, function(lines)
        text = lines
      end)
      T.wait(5000, function()
        return text ~= nil
      end)
      assert(text and text[1] == "mine", vim.inspect(text))
      vim.cmd "silent undo"
    end,
  },
  {
    "a long file keeps its undo history when another program saves it",
    function()
      killed()
      local text = ("x\n"):rep(12000)
      T.write(file, text)
      vim.cmd.edit(file)
      vim.api.nvim_buf_set_lines(0, 0, 1, false, { "mine" })
      vim.cmd "silent write"
      T.write(file, "mine\nother\n" .. text)
      T.wait(3000, function()
        vim.cmd "silent! checktime"
        return vim.api.nvim_buf_get_lines(0, 1, 2, false)[1] == "other"
      end)
      assert(vim.api.nvim_buf_get_lines(0, 1, 2, false)[1] == "other")
      vim.cmd "silent undo"
      vim.cmd "silent undo"
      assert(vim.api.nvim_buf_get_lines(0, 0, 1, false)[1] == "x", "the history is gone")
    end,
  },
}
