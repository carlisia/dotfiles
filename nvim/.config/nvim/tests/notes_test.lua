local T = dofile(vim.fn.stdpath "config" .. "/tests/lib.lua")

vim.api.nvim_exec_autocmds("User", { pattern = "VeryLazy" })
local inbox = T.dir .. "/vault/§ Inbox/"

-- Runs the command for a title and returns the name of the file it opened.
local function open(title)
  vim.cmd.enew()
  vim.cmd("CreateOrOpenNote " .. title)
  return vim.fs.basename(vim.api.nvim_buf_get_name(0))
end

T.run {
  {
    "titles that differ get notes that differ",
    function()
      local names = {}
      for _, title in ipairs { "日本語", "中文", "C++", "C", "50% off" } do
        local name = open(title)
        assert(name ~= "" and not names[name], ("%s opened %s"):format(title, name))
        names[name] = true
        assert(T.read(inbox .. name), name .. " is not in the inbox")
      end
      assert(open "C++" == "C++.md" and T.said "Note exists: C++.md")
    end,
  },
  {
    "a note named by its title's ASCII letters alone is found, and only by its own title",
    function()
      T.write(inbox .. "Whats up.md", "# What's up\n")
      T.write(inbox .. "F.md", "# F#\n")
      assert(open "What's up" == "Whats up.md")
      open "F"
      assert(T.said "does not hold the title 'F'")
    end,
  },
  {
    "a missing vault is named, and no folder is made in its place",
    function()
      local vault = vim.env.VAULT_MAIN
      vim.env.VAULT_MAIN = T.dir .. "/unmounted"
      pcall(open, "Lost")
      vim.env.VAULT_MAIN = vault
      assert(not vim.uv.fs_stat(T.dir .. "/unmounted"), "a vault was made")
      assert(T.said "$VAULT_MAIN")
    end,
  },
  {
    "each picker opens a note whose name holds # and %",
    function()
      local path = inbox .. "C# 50% notes.md"
      T.write(path, "**Fleeting**:: x\ngratitude:: y\n")
      local snacks_picker = Snacks.picker
      for _, name in ipairs { "inbox", "fleeting_notes", "gratitude" } do
        vim.cmd.enew()
        local opts
        Snacks.picker = setmetatable({}, {
          __index = snacks_picker,
          __call = function(_, given)
            opts = given
          end,
        })
        require("pickers." .. name)()
        Snacks.picker = snacks_picker
        local item = vim.iter(opts.items):find(function(i)
          return i.path:find("C# 50%", 1, true)
        end)
        opts.confirm({ close = function() end }, item)
        assert(vim.api.nvim_buf_get_name(0) == path, name .. " opened " .. vim.api.nvim_buf_get_name(0))
      end
    end,
  },
  {
    "Obsidian new makes a second note for a title used before",
    function()
      vim.cmd "Obsidian new Weekly plan"
      T.wait(500)
      local first = vim.api.nvim_buf_get_name(0)
      vim.cmd "Obsidian new Weekly plan"
      T.wait(500)
      local second = vim.api.nvim_buf_get_name(0)
      assert(first ~= second and T.read(first) and T.read(second), first .. " and " .. second)
    end,
  },
  {
    "two editors give their first notes different ids",
    function()
      local file = vim.fn.stdpath "config" .. "/lua/configs/obsidian.lua"
      local ids = {}
      for i = 1, 2 do
        local script = ([[NVIM_APPNAME=none nvim --headless --clean -c 'lua package.loaded["utils.obsidian"] = {}
          package.preload["obsidian"] = function() return {} end
          local text = table.concat(vim.fn.readfile("%s"), "\n")
          local body = text:match "note_id_func = (function.-\n  end),"
          io.stdout:write(loadstring("return " .. body)()())' -c 'qa!']]):format(file)
        ids[i] = T.child(script, "id" .. i).stdout
      end
      assert(ids[1]:find "nvm%-%w%w%w%w%w%w%w%w" and ids[1] ~= ids[2], vim.inspect(ids))
    end,
  },
  {
    "a link made from a selection leads to a note that exists",
    function()
      open "Garden"
      T.wait(5000, function()
        return vim.fn.maparg("<leader>oln", "x", false, true).callback ~= nil
      end)
      vim.api.nvim_buf_set_lines(0, -1, -1, false, { "order é seeds" })
      T.keys "G0wv$h<leader>oln"
      local id = vim.api.nvim_get_current_line():match "^order %[%[(nvm%-%w+)|é seeds%]%]$"
      assert(id, vim.api.nvim_get_current_line())
      assert((T.read(inbox .. id .. ".md") or ""):find("é seeds", 1, true), "the note is missing")
    end,
  },
  {
    "a new note opens under its title and keeps its text through a rename",
    function()
      open "Fix teh fence"
      assert(vim.api.nvim_get_current_line() == "" and vim.fn.getline(vim.fn.line "." - 1) == "# Fix teh fence")
      T.wait(5000, function()
        return #vim.lsp.get_clients { bufnr = 0, name = "obsidian-ls" } > 0
      end)
      vim.lsp.buf.rename "Fix the fence"
      T.wait(5000, function()
        return T.read(inbox .. "Fix the fence.md") ~= nil
      end)
      local text = T.read(inbox .. "Fix the fence.md") or "not renamed"
      assert(text:find("# Fix teh fence", 1, true), text)
    end,
  },
  {
    "the ids of created notes differ even when math.random repeats",
    function()
      local random = math.random
      math.random = function() -- luacheck: ignore 122
        return 1
      end
      local ids = {}
      for i = 1, 2 do
        ids[i] = (T.read(inbox .. open("Id " .. i)) or ""):match "id: (%S+)"
      end
      math.random = random -- luacheck: ignore 122
      assert(ids[1] and ids[2] and ids[1] ~= ids[2], vim.inspect(ids))
    end,
  },
}
