local T = dofile(vim.fn.stdpath "config" .. "/tests/lib.lua")

local home = vim.fn.stdpath "data" .. "/leetcode/"
local tree = table.concat({
  "/**",
  " * Definition for a binary tree node.",
  " * type TreeNode struct {",
  " *     Val int",
  " *     Left *TreeNode",
  " * }",
  " */",
  "func depth(root *TreeNode) int {",
  "    ",
  "}",
}, "\n")

-- Opens problem id as the plugin does, from what LeetCode would answer, without a request.
local function open(id, status, code)
  require("leetcode.config").setup()
  require("leetcode.utils").exec_hooks "enter"
  local slug = "problem-" .. id
  local question = require "leetcode-ui.question" { title_slug = slug, status = status, link = "" }
  question.q = {
    id = id,
    frontend_id = id,
    title_slug = slug,
    title = slug,
    code_snippets = { { lang_slug = "golang", code = code or tree } },
    testcase_list = { "[1]\n2", "[3]\n4" },
    meta_data = { params = { { name = "a", type = "integer[]" }, { name = "b", type = "integer" } } },
  }
  local unmounted = { unmount = function() end }
  question.info, question.description = unmounted, unmounted
  question:create_buffer()
  question.console = require "leetcode-ui.layout.console"(question)
  require("leetcode.utils").exec_hooks("question_enter", question)
  return question, home .. id .. "." .. slug .. ".go"
end

local function solution(body)
  return "// @leet start\nfunc depth(root *TreeNode) int {\n" .. body .. "\n}\n// @leet end\n"
end

T.run {
  {
    "a LeetCode key starts LeetCode when it is not running",
    function()
      local tabs = #vim.api.nvim_list_tabpages()
      T.write(T.dir .. "/work/a.txt", "a\n")
      vim.cmd("edit " .. T.dir .. "/work/a.txt")
      T.keys " Lr"
      assert(#vim.api.nvim_list_tabpages() > tabs and vim.bo.filetype == "leetcode.nvim", vim.bo.filetype)
    end,
  },
  {
    "a solved problem opens with its solution",
    function()
      T.write(home .. "1.problem-1.go", solution "\treturn 41")
      open("1", "ac")
      assert(T.lines():find("return 41", 1, true), T.lines())
    end,
  },
  {
    "leaving a solution saves it, half-written code included",
    function()
      local _, file = open "2"
      vim.api.nvim_buf_set_lines(0, -1, -1, false, { "func half(" })
      vim.cmd "tabnew"
      assert(T.read(file):find("func half(", 1, true), T.read(file))
    end,
  },
  {
    "opening the console saves the solution, and so does a run",
    function()
      local question, file = open "11"
      vim.api.nvim_buf_set_lines(question.bufnr, -1, -1, false, { "// before the console" })
      question.console:show()
      assert(T.read(file):find("// before the console", 1, true), T.read(file))
      vim.api.nvim_buf_set_lines(question.bufnr, -1, -1, false, { "// before the run" })
      question:editor_submit_lines(true)
      question.console:hide()
      assert(T.read(file):find("// before the run", 1, true), T.read(file))
    end,
  },
  {
    "closing the window of a solution saves it",
    function()
      local question, file = open "3"
      vim.api.nvim_buf_set_lines(0, -1, -1, false, { "// kept" })
      question:autocmds()
      vim.cmd "quit"
      assert(T.read(file):find("// kept", 1, true), T.read(file))
    end,
  },
  {
    "the menu is back on its first page once a problem is open",
    function()
      require("leetcode.config").setup()
      local cmd, auth = require "leetcode.command", require("leetcode.config").auth
      local set, signed_in, page = cmd.set_menu_page, auth.is_signed_in, nil
      cmd.set_menu_page = function(name)
        page = name
      end
      auth.is_signed_in = true
      local ok, why = pcall(open, "14")
      cmd.set_menu_page, auth.is_signed_in = set, signed_in
      assert(ok, why)
      assert(page == "menu", tostring(page))
    end,
  },
  {
    "a new Go file stands alone and defines the types of its snippet",
    function()
      local _, file = open "4"
      local text = T.read(file)
      local wanted =
        { "\n\n//go:build ignore\n\npackage main\n", "\ntype TreeNode struct {\n\tVal int\n", "\nvar _ = depth\n" }
      for _, part in ipairs(wanted) do
        assert(text:find(part, 1, true), text)
      end
      local before_code = text:sub(1, text:find("// @leet start", 1, true))
      assert(before_code:find("// @leet imports end", 1, true), text)
    end,
  },
  {
    "an older Go file gets the header once and keeps its code and imports",
    function()
      local file = home .. "5.problem-5.go"
      local old = '// @leet imports start\npackage main\n\nimport "sort"\n\n// @leet imports end\n\n'
        .. solution "\treturn 5"
      T.write(file, old)
      open "5"
      vim.cmd "bwipeout!"
      open "5"
      local text = T.read(file)
      for _, part in ipairs { "//go:build ignore", "package main", 'import "sort"', "return 5", "var _ = depth" } do
        local _, count = text:gsub(vim.pesc(part), "")
        assert(count == 1, count .. " of " .. part .. " in\n" .. text)
      end
      assert(text:find('"sort"', 1, true) < text:find("type TreeNode struct {\n\t", 1, true), text)
    end,
  },
  {
    "a file with no header at all gets one above its code",
    function()
      local file = home .. "6.problem-6.go"
      T.write(file, solution "\treturn 6")
      open "6"
      local text = T.read(file)
      assert(vim.startswith(text, "// @leet imports start\n\n//go:build ignore\n"), text)
      assert(vim.endswith(text, solution "\treturn 6"), text)
    end,
  },
  {
    "a new problem starts with the cursor in the function body, and a reopened one where it was",
    function()
      open "7"
      assert(vim.fn.getline(vim.fn.line "." - 1):find "^func depth", vim.fn.getline ".")
      vim.fn.search "@leet end"
      local line = vim.fn.line "."
      vim.cmd "tabnew"
      vim.cmd "bwipeout! 7.problem-7.go"
      open "7"
      assert(vim.fn.line "." == line, vim.fn.line "." .. " instead of " .. line)
    end,
  },
  {
    "o continues a comment in the scratch area only",
    function()
      open "8"
      vim.api.nvim_buf_set_lines(0, -1, -1, false, { "", "// a thought" })
      vim.cmd "normal! G"
      vim.cmd "doautocmd CursorMoved"
      T.keys "oanother<Esc>"
      assert(vim.fn.getline "." == "// another", vim.fn.getline ".")
      T.keys "o// typed / whole<Esc>"
      assert(vim.fn.getline "." == "// typed / whole", vim.fn.getline ".")
      vim.fn.search("@leet start", "b")
      vim.cmd "doautocmd CursorMoved"
      T.keys "ox<Esc>"
      assert(vim.fn.getline "." == "x", vim.fn.getline ".")
    end,
  },
  {
    "changed test cases are kept until they are reset",
    function()
      local function cases()
        local question = open "9"
        return question.console.testcase
      end
      local first = cases()
      assert(first:content() == "[1]\n2\n[3]\n4", first:content())
      first:append "[5]\n6"
      vim.cmd "bwipeout!"
      local second = cases()
      assert(second:content() == "[1]\n2\n[3]\n4\n[5]\n6", second:content())
      second:reset()
      vim.cmd "bwipeout!"
      local third = cases()
      assert(third:content() == "[1]\n2\n[3]\n4", third:content())
    end,
  },
  {
    "a compile error of a submission names the line in the editor, and a run is left as it is",
    function()
      local question = open "10"
      local first = question:editor_section_range("code").start_i
      local result = question.console.result
      local shown
      result.renderer.handle_res = function(_, item)
        shown = item.full_compile_error
      end
      result.draw = function() end
      local handle = function(submission)
        result:handle {
          _ = { hl = "Normal", submission = submission },
          status_code = 20,
          full_compile_error = "Line 3: Char 9: x",
        }
      end
      handle(true)
      assert(shown == ("Line %d: Char 9: x"):format(first + 2), shown)
      handle(false)
      assert(shown == "Line 3: Char 9: x", shown)
    end,
  },
  {
    "a request that cannot reach leetcode.com answers with an error",
    function()
      local curl = require "plenary.curl"
      local post = curl.post
      curl.post = function(_, params)
        params.on_error { exit = 6, message = "", stderr = "" }
      end
      local api = require "leetcode.api.utils"
      local got
      api.post("/x", {
        callback = function(_, err)
          got = err
        end,
      })
      T.wait(1000, function()
        return got ~= nil
      end)
      local _, err = api.post("/x", {})
      curl.post = post
      assert(got and got.unreachable, vim.inspect(got))
      assert(err and err.unreachable, vim.inspect(err))
    end,
  },
  {
    "the hints window lists the hints, shows each one whole and keeps wrapping",
    function()
      local question = open "12"
      question.q.hints = { "First half.<br><br>Second half.", "<p>One.</p>\n\n<p>Two.</p>" }
      question.q.similar = {}
      question.q.topic_tags = {}
      local info = require "leetcode-ui.popup.info"(question)
      info:show()
      assert(vim.fn.getline("."):find("1/2", 1, true), T.lines())
      assert(not T.lines():find("half", 1, true), T.lines())
      T.keys "<Tab>"
      assert(T.lines():find "First half%.%s+Second half%.", T.lines())
      T.keys "<Tab>"
      assert(vim.fn.getline("."):find("2/2", 1, true) and T.lines():find "One%..*Two%.", T.lines())
      T.keys "<Tab>"
      assert(vim.fn.getline("."):find("2/2", 1, true), T.lines())
      T.keys "<Esc>"
      assert(vim.api.nvim_get_current_buf() == question.bufnr, "Esc left the window open")
      info:show()
      assert(vim.wo.wrap, "long hints are cut off")
      info:hide()
    end,
  },
  {
    "a daily question newer than the saved list is found in a fresh one, with one notice",
    function()
      require("leetcode.config").setup()
      require("leetcode.utils").exec_hooks "enter"
      local config, api = require "leetcode.config", require "leetcode.api.problems"
      local list, Question = require "leetcode.cache.problemlist", require "leetcode-ui.question"
      local opening = require "configs.leetcode_open"
      local signed_in, ask, all, mount = config.auth.is_signed_in, opening.ask, api.all, Question.mount
      config.auth.is_signed_in = true
      list.write { data = {} }
      local opened, answer, asked = {}, nil, 0
      opening.ask = function(_, _, cb)
        asked, answer = asked + 1, cb
      end
      api.all = function(cb)
        cb { { title_slug = "new-one", title = "New One", frontend_id = "9999", paid_only = false } }
      end
      Question.mount = function(self)
        opened[#opened + 1] = self.cache.title_slug
      end
      vim.cmd "Leet daily"
      vim.cmd "Leet daily"
      T.wait(200)
      local loading = T.said "Loading today's question"
      answer { todayRecord = { question = { title_slug = "new-one" } } }
      T.wait(1000, function()
        return T.said "Today's question: 9999. New One"
      end)
      answer = nil
      vim.cmd "Leet daily"
      local again = answer ~= nil
      answer(nil, { msg = "no network" })
      T.wait(1000, function()
        return T.said "no network"
      end)
      config.auth.is_signed_in, opening.ask, api.all, Question.mount = signed_in, ask, all, mount
      assert(loading and T.said "Today's question: 9999. New One", table.concat(T.notes, "\n"))
      assert(vim.deep_equal(opened, { "new-one" }) and asked == 2 and again, vim.inspect { opened, asked, again })
      assert(T.said "no network", table.concat(T.notes, "\n"))
    end,
  },
  {
    "a random problem is one left to solve that the account may open",
    function()
      require("leetcode.config").setup()
      require("leetcode.utils").exec_hooks "enter"
      local function problem(slug, status, difficulty, paid)
        return { title_slug = slug, status = status, difficulty = difficulty, paid_only = paid }
      end
      local all = {
        problem("done", "ac", "Easy", false),
        problem("paid", "todo", "Easy", true),
        problem("new", "todo", "Easy", false),
        problem("begun", "notac", "Hard", false),
      }
      local function drawn(opts)
        return vim.tbl_map(function(p)
          return p.title_slug
        end, require("configs.leetcode_random").candidates(all, opts))
      end
      assert(vim.deep_equal(drawn {}, { "new", "begun" }), vim.inspect(drawn {}))
      assert(vim.deep_equal(drawn { difficulty = { "hard" } }, { "begun" }))
      assert(vim.deep_equal(drawn { status = { "ac" } }, { "done" }))
      local cmd = require "leetcode.command"
      assert(cmd.commands.random[1] == require("configs.leetcode_random").open, "the command draws as before")
    end,
  },
  {
    "the main menu opens the daily question, and a key pressed before LeetCode runs does its work",
    function()
      require("leetcode.config").setup()
      require("leetcode.utils").exec_hooks "enter"
      local names = {}
      for _, item in ipairs(require("leetcode-ui.group.page.menu")._.items) do
        if item.class and item.class.name == "LeetMenuButtons" then
          for _, button in ipairs(item._.items) do
            names[#names + 1] = button:content()
          end
        end
      end
      assert(names[2] and names[2]:find "Daily", vim.inspect(names))
      local cmd = require "leetcode.command"
      local page, ran = cmd.set_menu_page, 0
      cmd.set_menu_page = function() end
      local stats = require("leetcode.config").stats.update
      require("leetcode.config").stats.update = function() end
      vim.api.nvim_create_user_command("CountRuns", function()
        ran = ran + 1
      end, {})
      require("configs.leetcode_signin").once_signed_in "CountRuns"
      cmd.start_user_session()
      cmd.start_user_session()
      cmd.set_menu_page, require("leetcode.config").stats.update = page, stats
      assert(ran == 1, ran)
    end,
  },
  {
    "the last submission replaces the code, but never what was typed while it loaded",
    function()
      local question = open "13"
      local config, utils = require "leetcode.config", require "leetcode.utils"
      local api = require "leetcode.api.question"
      local signed_in, curr, latest = config.auth.is_signed_in, utils.curr_question, api.latest_submission
      config.auth.is_signed_in = true
      utils.curr_question = function()
        return question
      end
      local answer
      api.latest_submission = function(_, _, cb)
        answer = cb
      end
      local sent = { code = "func depth() int {\r\n\treturn 1\r\n}\r\n" }
      local function ask(change, res, err, said)
        vim.cmd "Leet last_submit"
        change()
        answer(res, err)
        T.wait(1000, function()
          return T.said(said)
        end)
        assert(T.said(said), said .. " is not in\n" .. table.concat(T.notes, "\n"))
      end
      local function nothing() end
      local ok, why = pcall(function()
        ask(nothing, nil, { status = 404, msg = "x" }, "Nothing submitted in golang")
        ask(function()
          local row = question:editor_section_range("code").start_i
          vim.api.nvim_buf_set_lines(question.bufnr, row, row, false, { "\t// typed meanwhile" })
        end, sent, nil, "your code changed while it loaded")
        assert(T.lines():find("// typed meanwhile", 1, true) and not T.lines():find("return 1", 1, true), T.lines())
        ask(nothing, sent, nil, "Undo (u) returns the code you had")
        assert(T.lines():find("func depth() int {\n\treturn 1\n}\n// @leet end", 1, true), T.lines())
        local tick = vim.b[question.bufnr].changedtick
        ask(nothing, sent, nil, "the same as your last submission")
        assert(vim.b[question.bufnr].changedtick == tick, "the same code was written again")
        vim.cmd "silent undo"
        assert(T.lines():find("// typed meanwhile", 1, true), T.lines())
      end)
      config.auth.is_signed_in, utils.curr_question, api.latest_submission = signed_in, curr, latest
      assert(ok, why)
    end,
  },
  {
    "a problem downloads without blocking, the last one chosen opens, and the next time needs no request",
    function()
      require("leetcode.config").setup()
      require("leetcode.utils").exec_hooks "enter"
      local Question, api = require "leetcode-ui.question", require "leetcode.api.utils"
      local query, handle_mount = api.query, Question.handle_mount
      local asked, opened = {}, {}
      api.query = function(_, variables, opts)
        asked[#asked + 1] = { slug = variables.titleSlug, answer = opts.callback }
      end
      Question.handle_mount = function(self)
        opened[#opened + 1] = self.q.title_slug
      end
      local function mount(slug)
        Question({ title_slug = slug, title = slug, frontend_id = "7" }):mount()
      end
      local function answer(n)
        local snippets = { { lang_slug = "golang", code = tree } }
        local question = { title_slug = asked[n].slug, content = "<p>x</p>", meta_data = "{}", stats = "{}" }
        question.code_snippets = snippets
        asked[n].answer { data = { question = question } }
      end
      local ok, why = pcall(function()
        mount "first"
        mount "first"
        assert(#asked == 1 and #opened == 0, "asked " .. #asked .. ", opened " .. #opened)
        mount "second"
        answer(1)
        answer(2)
        assert(vim.deep_equal(opened, { "second" }), vim.inspect(opened))
        mount "first"
        T.wait(1000, function()
          return #opened == 2
        end)
        assert(opened[2] == "first" and #asked == 2, vim.inspect { opened, #asked })
        mount "third"
        asked[3].answer(nil, { msg = "Can't reach leetcode.com." })
        T.wait(1000, function()
          return T.said "third not opened: Can't reach leetcode.com."
        end)
        assert(T.said "third not opened: Can't reach leetcode.com.", table.concat(T.notes, "\n"))
      end)
      api.query, Question.handle_mount = query, handle_mount
      assert(ok, why)
    end,
  },
  {
    "a progress notice is one window from its first repeat, and an expired cookie names the way out",
    function()
      require("leetcode.config").setup()
      require("leetcode.utils").exec_hooks "enter"
      local ids, notify = {}, vim.notify
      vim.notify = function(_, _, opts)
        ids[#ids + 1] = opts.id or "none"
        return opts.id
      end
      local spinner = require("leetcode.logger.spinner"):start("loading", "points")
      for _ = 1, 4 do
        spinner:replace()
      end
      spinner:success "loaded"
      T.wait(200)
      vim.notify = notify
      local first = ids[1]
      for _, id in ipairs(ids) do
        assert(id == first and id ~= "none", vim.inspect(ids))
      end
      local err = require("leetcode.api.utils").check_err { status = 403 }
      assert(err.msg:find("<leader>Lk", 1, true), err.msg)
    end,
  },
  {
    "a number in the problem list finds the problem with that number first",
    function()
      local sorter = require("telescope.config").values.generic_sorter {}
      local function score(line)
        return sorter:scoring_function("217", line, {}, function() end, function() end)
      end
      assert(score "217. Contains Duplicate  contains-duplicate" < score "2170. A  a")
      assert(score "15. 3Sum  3sum" == -1)
    end,
  },
  {
    "words typed in the problem list keep the problems they describe",
    function()
      local sorter = require("telescope.config").values.generic_sorter {}
      local function kept(prompt, line)
        return sorter:scoring_function(prompt, line, {}, function() end, function() end) ~= -1
      end
      local sum = "1. Two Sum  two-sum\teasy todo"
      assert(kept("easy todo", sum) and kept("two easy", sum) and kept("1.", sum))
      assert(not kept("hard", sum) and not kept("easy solved", sum) and not kept("easy three", sum))
      assert(kept("todo list", "1166. Design a Todo List  x\tmedium solved"))
    end,
  },
  {
    "Enter in a picker waits for the result of what was typed",
    function()
      local items = {}
      for i = 1, 3000 do
        items[i] = i .. ". problem"
      end
      local chosen
      require("telescope.pickers")
        .new({}, {
          finder = require("telescope.finders").new_table { results = items },
          sorter = require("telescope.config").values.generic_sorter {},
          attach_mappings = function(buf)
            local actions = require "telescope.actions"
            actions.select_default:replace(function()
              chosen = require("telescope.actions.state").get_selected_entry()
              actions.close(buf)
            end)
            return true
          end,
        })
        :find()
      local picker = require("telescope.actions.state").get_current_picker(vim.api.nvim_get_current_buf())
      picker:reset_prompt "2170"
      vim.fn.maparg("<CR>", "i", false, true).callback()
      T.keys "<Esc>"
      assert(chosen and chosen[1] == "2170. problem", vim.inspect(chosen))
    end,
  },
  {
    "restarting a Neovim started for LeetCode leaves the session out",
    function()
      local restart, argv, got = vim.cmd.restart, vim.fn.argv, {}
      rawset(vim.cmd, "restart", function(opts)
        got[#got + 1] = opts.bang
      end)
      T.keys "\\R"
      vim.fn.argv = function()
        return "leetcode.nvim"
      end
      T.keys "\\R"
      vim.fn.argv = argv
      rawset(vim.cmd, "restart", restart)
      assert(vim.deep_equal(got, { false, true }), vim.inspect(got))
    end,
  },
}
