local M = {}

M.vim = {
  { "<leader>la", "vim.lsp.buf.code_action", "Code action" },
  { "K", "vim.lsp.buf.hover", "Hover" },
  { "<leader>ln", "require('nvchad.lsp.renamer')", "Rename identifier under cursor" },
  { "<leader>lg", "vim.lsp.buf.signature_help", "Signature" },
  {
    "]d",
    "function() vim.diagnostic.jump { count = 1, on_jump = function() vim.diagnostic.open_float() end } end",
    "Next diagnostic",
  },
  {
    "[d",
    "function() vim.diagnostic.jump { count = -1, on_jump = function() vim.diagnostic.open_float() end } end",
    "Prev diagnostic",
  },
}

M.lsp_keys = {
  toggle_format_os = "\\F",
  toggle_inlay_hints = "\\y",
  diagnostics = "<leader>lp",
  declaration = "<leader>lc",
  definition = "<leader>ld",
  implementation = "<leader>li",
  references = "<leader>lr",
  symbols = "<leader>ls",
  type_definition = "<leader>lt",
  ws_symbols = "<leader>lS",
}

local toggles = require "utils.toggles"
local _, snacks = pcall(require, "snacks")

-- Runs a go.nvim command from the buffer's go.mod dir, then restores the cwd. go.nvim
-- spawns `go test` in nvim's cwd, which may be a repo root with the module in a subdir.
-- cmd is an Ex command string or a function. path, when given, picks the module
-- holding that file or dir in place of the buffer's.
local function in_go_module(cmd, path)
  local run = type(cmd) == "function" and cmd or function()
    vim.cmd(cmd)
  end
  local root = vim.fs.root(path or 0, "go.mod")
  if not root then
    return run()
  end
  local prev = vim.fn.getcwd(-1, -1)
  vim.cmd.cd(root)
  local ok, err = pcall(run)
  vim.cmd.cd(prev)
  if not ok then
    error(err)
  end
end

-- Names in the current buffer that `go test` treats as tests: Test, Example or Fuzz
-- followed by end-of-name or a non-lowercase letter. GoTestFile matches by substring,
-- so it picks helpers like newTestClient and runs nothing.
local function go_buffer_test_names()
  local names = {}
  for _, line in ipairs(vim.api.nvim_buf_get_lines(0, 0, -1, false)) do
    local name = line:match "^func%s+(%u[%w_]*)%s*%("
    if name then
      for _, prefix in ipairs { "Test", "Example", "Fuzz" } do
        local rest = name:sub(#prefix + 1)
        if name:sub(1, #prefix) == prefix and not rest:match "^%l" then
          table.insert(names, name)
          break
        end
      end
    end
  end
  return names
end

-- The buffer's package as a path relative to its module root, such as "./" or
-- "./cmd/server", for a go command run from that root.
local function buffer_pkg()
  local root = vim.fs.root(0, "go.mod") or vim.fn.getcwd()
  local dir = vim.fs.relpath(root, vim.fn.expand "%:p:h") or "."
  return "./" .. (dir == "." and "" or dir)
end

-- Returns a function that runs `go test` in go.nvim's float, from the module root.
-- scope "file" runs the buffer's tests, or its whole package when it has none, such
-- as a helpers file; "package" runs the buffer's package; "project" runs ./... .
-- flags, such as "-v" or "-race", go right after `go test`.
local function go_test(scope, flags)
  return function()
    local pkg = buffer_pkg()
    local cmd = "go test" .. (flags and " " .. flags or "")
    if scope == "project" then
      cmd = cmd .. " ./..."
    else
      cmd = cmd .. " " .. pkg
      local names = scope == "file" and go_buffer_test_names() or {}
      if #names > 0 then
        cmd = cmd .. " -run '^(" .. table.concat(names, "|") .. ")$'"
      end
    end
    in_go_module(function()
      require("go.term").run { cmd = cmd, autoclose = false }
    end)
  end
end
M.lsp = {
  toggle_format_os = { toggles.autoformat_on_save, "Toggle 'format on save'" },
  diagnostics = {
    function()
      snacks.picker.diagnostics()
    end,
    "Code diagnostics",
  },
  declaration = {
    function()
      -- Go declares a name where it defines it, and gopls has no answer for a declaration.
      if vim.bo.filetype == "go" then
        snacks.picker.lsp_definitions { filter = { cwd = false } }
      else
        snacks.picker.lsp_declarations()
      end
    end,
    "Declaration",
  },
  definition = {
    function()
      -- The global picker filter has cwd = true, which drops every result outside the
      -- cwd, so Go stdlib definitions (under GOROOT) vanish. Lift it for Go only.
      if vim.bo.filetype == "go" then
        snacks.picker.lsp_definitions { filter = { cwd = false } }
      else
        snacks.picker.lsp_definitions()
      end
    end,
    "Definition",
  },
  implementation = {
    function()
      -- Same cwd filter lift as definition above, so what implements io.Reader shows in Go.
      if vim.bo.filetype == "go" then
        snacks.picker.lsp_implementations { filter = { cwd = false } }
      else
        snacks.picker.lsp_implementations()
      end
    end,
    "Implementation",
  },
  references = {
    function()
      snacks.picker.lsp_references()
    end,
    "References",
  },
  symbols = {
    function()
      snacks.picker.lsp_symbols()
    end,
    "Symbols",
  },
  type_definition = {
    function()
      -- Same cwd filter lift as definition above, so stdlib types resolve in Go.
      if vim.bo.filetype == "go" then
        snacks.picker.lsp_type_definitions { filter = { cwd = false } }
      else
        snacks.picker.lsp_type_definitions()
      end
    end,
    "Type definition",
  },
  ws_symbols = {
    function()
      snacks.picker.lsp_workspace_symbols()
    end,
    "Workspace symbols",
  },
}

M.go_keys = {
  -- debug
  da = "\\g",
  db = "<leader>db",
  dc = "<leader>dc",
  de = "<leader>de",
  df = "<leader>df",
  dj = "<leader>dj",
  dk = "<leader>dk",
  dl = "<leader>dl",
  ds = "<leader>ds",
  dt = "<leader>dt",

  -- language
  la = "<leader>la",
  lf = "<leader>lf",
  ljc = "<leader>ljc",
  ljj = "<leader>ljj",
  ljs = "<leader>ljs",
  ln = "<leader>ln",
  lo = "<leader>lo",
  lv = "<leader>lv",
  ly = "\\y",

  -- run
  rb = "<leader>rb",
  rc = "<leader>rc",
  rd = "<leader>rd",
  re = "<leader>re",
  rI = "<leader>rI",
  rL = "<leader>rL",
  rl = "<leader>rl",
  rr = "<leader>rr",
  rR = "<leader>rR",

  -- go mod
  md = "<leader>md",
  mi = "<leader>mi",
  mr = "<leader>mr",
  mt = "<leader>mt",
  mv = "<leader>mv",
  mw = "<leader>mw",

  -- tests
  ta = "<leader>ta",
  tc = "<leader>tc",
  ti = "\\t",
  tf = "<leader>tf",
  tF = "<leader>tF",
  tp = "<leader>tp",
  tP = "<leader>tP",
  tr = "<leader>tr",
  tvf = "<leader>tvf",
  tvF = "<leader>tvF",
  tm = "<leader>tm",
  ts = "<leader>ts",
  tt = "<leader>tt",

  -- utilities
  uc = "<leader>uc",
  ue = "<leader>ue",
  ug = "<leader>ug",
  ui = "<leader>ui",
  ul = "<leader>ul",
  un = "<leader>un",
  uu = "<leader>uu",
  uV = "<leader>uV",
  uv = "<leader>uv",
}

M.go = {
  gonvim = {
    da = { "<cmd>GoBreakToggle<cr>", "Toggle 'breakpoint'" },
    db = { "<cmd>GoBreakSave<cr>", "Save breakpoints" },
    dc = { "<cmd>GoDbgContinue<cr>", "Continue debugger session" },
    de = { "<cmd>GoDbgStop<cr>", "End debugger session" },
    df = { "<cmd>GoDbgConfig<cr>", "Open debugger config" },
    dj = { "<cmd>GoCreateLaunch<cr>", "Create launch.json config" },
    dk = { "<cmd>GoDbgKeys<cr>", "Key mappings" },
    dl = { "<cmd>GoBreakLoad<cr>", "Load saved breakpoints" },
    ds = { "<cmd>GoDebug<cr>", "Start debugger" },

    la = { "<cmd>GoCodeAction<cr>", "Go: Code action" },
    lf = { "<cmd>GoFmt<cr>", "Go: Format" },
    ljc = { "<cmd>GoClearTag<cr>", "Go: Clear all struct tags" },
    ljj = { "<cmd>GoAddTag<cr>", "Go: Add struct tags" },
    ljs = { "<cmd>GoJson2Struct<cr>", "Go: Convert JSON to struct" },
    ln = { "<cmd>GoRename<cr>", "Go: Rename identifier under cursor" },
    lo = { "<cmd>GoPkgOutline<cr>", "Go: Outline" },
    lv = {
      function()
        in_go_module "GoVet"
      end,
      "Go: Run go vet",
    },
    ly = { "<cmd>GoToggleInlay<cr><cmd>redrawstatus<cr>", "Go: Toggle 'inlay hints'" },

    -- go.nvim runs these go mod commands from nvim's cwd unless the buffer is go.mod
    -- itself; GoModTidy goes through gopls, which finds the module on its own.
    md = {
      function()
        in_go_module "GoModDnld"
      end,
      "go mod download",
    },
    mi = { "<cmd>GoModInit<cr>", "go mod init" },
    mr = { "<cmd>Gomvp<cr>", "go mod rename" },
    mt = { "<cmd>GoModTidy<cr>", "go mod tidy" },
    mv = {
      function()
        in_go_module "GoModVendor"
      end,
      "go mod vendor",
    },
    mw = {
      function()
        in_go_module "GoModWhy"
      end,
      "go mod why",
    },

    rb = {
      -- Runs in go.nvim's float, not GoBuild: GoBuild drops flags like -v, and its job
      -- runner reports any stderr as a failure, where `go build -v` lists packages. -v
      -- names only packages it compiles, so a cached build is silent; `go list` names
      -- every package `./...` covered.
      function()
        in_go_module "lua require('go.term').run({ cmd = 'go build -v ./... && go list ./... && echo build ok', autoclose = false })"
      end,
      "Build all packages in module (verbose)",
    },
    rc = { "<cmd>GoCmt<cr>", "Add comment" },
    rd = { "<cmd>GoDoc<cr>", "Show documentation for identifier" },
    re = { "<cmd>GoEnum<cr>", "Generate Go enums" },
    rI = { "<cmd>GoImports<cr>", "Manage imports" },
    rL = { "<cmd>GoListImports<cr>", "List imports" },
    rl = { "<cmd>GoCodeLenAct<cr>", "Code lens" },
    rr = {
      -- Not GoRun: it runs `go run .` from nvim's cwd, and its option parser reads
      -- -race as its own -r option with value "ace", so go run never sees -race.
      function()
        local cmd = "go run -race " .. buffer_pkg()
        in_go_module(function()
          require("go.term").run { cmd = cmd, autoclose = false }
        end)
      end,
      "Run buffer's package (race)",
    },
    rR = {
      function()
        local full_path = vim.fn.expand "%:p"
        local rel_path = vim.fn.fnamemodify(full_path, ":.")
        local input = vim.fn.input {
          prompt = "Path to file > ",
          default = rel_path,
          completion = "file",
        }
        if input == nil or input == "" then
          return
        end
        -- input is relative to nvim's cwd; the command runs from the module root.
        local abs = vim.fn.fnamemodify(input, ":p"):gsub("/$", "")
        local root = vim.fs.root(abs, "go.mod") or vim.fn.getcwd()
        local rel = vim.fs.relpath(root, abs) or abs
        local target = vim.fn.isdirectory(abs) == 1 and "./" .. (rel == "." and "" or rel) or rel
        local cmd = "go run -race " .. vim.fn.shellescape(target)
        in_go_module(function()
          require("go.term").run { cmd = cmd, autoclose = false }
        end, abs)
      end,
      "Run... (race)",
    },

    ta = { "<cmd>GoAddTest<cr>", "Add unit test for function" },
    tc = {
      function()
        in_go_module "GoCoverage"
      end,
      "Run test coverage",
    },
    ti = { "<cmd>GoAlt<cr>", "Toggle 'test/implementation'" },
    tF = { go_test "file", "Test current file" },
    tp = { go_test "package", "Test current package" },
    tP = { go_test "project", "Test entire project" },
    tr = { go_test("project", "-race"), "Test entire project (race)" },
    tf = {
      function()
        in_go_module "GoTestFunc"
      end,
      "Test current function",
    },
    tvF = { go_test("file", "-v"), "Test current file (verbose)" },
    tvf = {
      function()
        in_go_module "GoTestFunc -v"
      end,
      "Test current function (verbose)",
    },
    tm = { "<cmd>GoMockGen<cr>", "Generate mocks" },
    ts = {
      function()
        in_go_module "GoTestSum"
      end,
      "Run tests with summary",
    },
    tt = {
      function()
        local choices = {
          { label = "Run All Tests", cmd = "GoTestSum --format dots" },
          { label = "Run with test names", cmd = "GoTestSum --format testname" },
          { label = "Run with package names", cmd = "GoTestSum --format pkgname" },
        }
        vim.ui.select(choices, {
          prompt = "Choose test option:",
          format_item = function(item)
            return item.label
          end,
        }, function(choice)
          if not choice then
            return
          end
          in_go_module(choice.cmd)
        end)
      end,
      "Run Go tests",
    },

    uc = { "<cmd>GoCheat<cr>", "Cheat sheet" },
    ue = { "<cmd>GoEnv<cr>", "Load environment variables" },
    ug = { "<cmd>GoGet<cr>", "Get packages" },
    ui = { "<cmd>GoInstallBinaries<cr>", "Install binaries" },
    -- GoLint, Govulncheck and GoVet check packages relative to nvim's cwd, so each runs
    -- from the buffer's module root.
    ul = {
      function()
        in_go_module "GoLint"
      end,
      "Lint",
    },
    un = { "<cmd>GoNew<cr>", "New file from template" },
    uu = { "<cmd>GoUpdateBinaries<cr>", "Update binaries" },
    uV = {
      function()
        in_go_module "GoVulnCheck"
      end,
      "Run vulnerability check",
    },
    uv = {
      function()
        in_go_module "GoVet"
      end,
      "Run go vet for static analysis",
    },
  },
}

return M
