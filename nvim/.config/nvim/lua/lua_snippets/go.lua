-- Go snippets. These are the only Go snippets loaded: friendly-snippets' go.json is
-- excluded in init.lua and go.nvim's set is off (luasnip = false in go_plugins.lua).
--
-- The expansions target Go 1.27 and are written in its idioms: go vet and every go fix
-- modernizer of go1.27.1 leave them unchanged. A snippet whose code needs a release
-- newer than Go 1.20 starts its dscr with [Go 1.N+: feature], the release that added
-- the feature it uses. In a module whose go directive is older, the build fails, except
-- the [Go 1.22+] ServeMux pattern: an older Go reads it as a host and never matches.
local ls = require "luasnip"
local s = ls.snippet
local sn = ls.snippet_node
local t = ls.text_node
local i = ls.insert_node
local d = ls.dynamic_node
local fmt_extras = require "luasnip.extras.fmt"

-- fmta with templates indented by two spaces per Go level instead of tabs. A tab after
-- the Lua indent fails luacheck (W621); indent_string turns each leading "  " into one
-- indent unit, which LuaSnip expands as a tab in Go buffers.
local function fmta(str, nodes)
  return fmt_extras.fmta(str, nodes, { indent_string = "  " })
end
local rep = require("luasnip.extras").rep

local func_types = {
  function_declaration = true,
  method_declaration = true,
  func_literal = true,
}

-- Returns the result types of the function enclosing the cursor, as source text, the
-- set of its type parameter names, and whether it is func main. Returns nil when the
-- cursor is not inside a function or no Go parser is available.
local function enclosing_results()
  local ok, parser = pcall(vim.treesitter.get_parser, 0, "go")
  if not ok or not parser then
    return nil
  end
  parser:parse()
  local node = vim.treesitter.get_node { ignore_injections = true }
  while node and not func_types[node:type()] do
    node = node:parent()
  end
  if not node then
    return nil
  end

  local name = node:field("name")[1]
  local is_main = node:type() == "function_declaration"
    and name ~= nil
    and vim.treesitter.get_node_text(name, 0) == "main"

  local tparams = {}
  for _, list in ipairs(node:field "type_parameters") do
    for decl in list:iter_children() do
      for _, tp in ipairs(decl:field "name") do
        tparams[vim.treesitter.get_node_text(tp, 0)] = true
      end
    end
  end

  local result = node:field("result")[1]
  if not result then
    return {}, tparams, is_main
  end
  if result:type() ~= "parameter_list" then
    return { vim.treesitter.get_node_text(result, 0) }, tparams, is_main
  end
  local types = {}
  for decl in result:iter_children() do
    if decl:type() == "parameter_declaration" then
      local text = vim.treesitter.get_node_text(decl:field("type")[1], 0)
      for _ = 1, math.max(#decl:field "name", 1) do
        types[#types + 1] = text
      end
    end
  end
  return types, tparams, is_main
end

-- Returns the zero value literal for a Go type written as source text. Named types
-- that are not type parameters get a composite literal, which is wrong for named
-- non-struct types (time.Duration); each value is an insert node, so it can be edited.
local function zero_value(ty, tparams)
  if tparams[ty] then
    return "*new(" .. ty .. ")"
  end
  if ty == "string" then
    return '""'
  end
  if ty == "bool" then
    return "false"
  end
  if
    ty:match "^u?int%d*$"
    or ty:match "^float%d+$"
    or ty:match "^complex%d+$"
    or ty == "byte"
    or ty == "rune"
    or ty == "uintptr"
  then
    return "0"
  end
  if
    ty == "error"
    or ty == "any"
    or ty:match "^%*"
    or ty:match "^%[%]"
    or ty:match "^map%["
    or ty:match "^<?%-?chan"
    or ty:match "^func"
    or ty:match "^interface"
  then
    return "nil"
  end
  return ty .. "{}"
end

-- Builds the dynamic node body for a return statement that hands an error back to the
-- caller, with zero values for every other result. err_expr is the error expression,
-- "err" when omitted. With wrap, each error result is fmt.Errorf("<msg>: %w", err_expr).
-- In func main, which cannot return it, it exits with log.Fatal(err_expr), or
-- log.Fatalf("<msg>: %v", err_expr) with wrap.
local function error_return(wrap, err_expr)
  err_expr = err_expr or "err"

  local function err_nodes(idx)
    if wrap then
      return { t 'fmt.Errorf("', i(idx, "msg"), t(': %w", ' .. err_expr .. ")") }
    end
    return { i(idx, err_expr) }
  end

  return function()
    local types, tparams, is_main = enclosing_results()
    if is_main then
      if wrap then
        return sn(nil, { t 'log.Fatalf("', i(1, "msg"), t(': %v", ' .. err_expr .. ")") })
      end
      return sn(nil, t("log.Fatal(" .. err_expr .. ")"))
    end
    if types == nil then
      local nodes = { t "return " }
      vim.list_extend(nodes, err_nodes(1))
      return sn(nil, nodes)
    end
    if #types == 0 then
      return sn(nil, t "return")
    end
    local nodes = { t "return " }
    local idx = 1
    for k, ty in ipairs(types) do
      if k > 1 then
        nodes[#nodes + 1] = t ", "
      end
      if ty == "error" then
        vim.list_extend(nodes, err_nodes(idx))
      else
        nodes[#nodes + 1] = i(idx, zero_value(ty, tparams))
      end
      idx = idx + 1
    end
    return sn(nil, nodes)
  end
end

return {
  -- Errors (triggers start with err) -----------------------------------------------

  s(
    {
      trig = "errif",
      dscr = {
        "if err != nil, return zero values and err.",
        "The return line is built from the enclosing function's results:",
        "a zero value for each, err for the error. In func main it calls",
        "log.Fatal(err) instead; outside a function, plain return err.",
      },
    },
    fmta(
      [[
        if err != nil {
          <>
        }
      ]],
      { d(1, error_return(false)) }
    )
  ),

  s(
    {
      trig = "errifw",
      dscr = {
        "if err != nil, return zero values and a wrapped err.",
        'Like errif, but wraps: fmt.Errorf("msg: %w", err), so errors.Is and',
        "errors.AsType still see the original. In func main: log.Fatalf.",
      },
    },
    fmta(
      [[
        if err != nil {
          <>
        }
      ]],
      { d(1, error_return(true)) }
    )
  ),

  s(
    {
      trig = "errcall",
      dscr = {
        "Call, then if err != nil return, in one statement.",
        "err is scoped to the if, so it does not clash with other errs.",
        "Use when the call returns only an error. The return line matches",
        "the enclosing function's results, as in errif.",
      },
    },
    fmta(
      [[
        if err := <>; err != nil {
          <>
        }
      ]],
      { i(1, "f()"), d(2, error_return(false)) }
    )
  ),

  s({
    trig = "errsent",
    dscr = {
      "Sentinel error: a package-level value callers compare with",
      "errors.Is(err, ErrNotFound). Name it Err...; the message is",
      "lowercase, without trailing punctuation.",
    },
  }, fmta([[var Err<> = errors.New("<>")]], { i(1, "NotFound"), i(2, "not found") })),

  s(
    { trig = "erris", dscr = "errors.Is check" },
    fmta(
      [[
        if errors.Is(err, <>) {
          <>
        }
      ]],
      { i(1, "ErrNotFound"), i(0) }
    )
  ),

  s(
    {
      trig = "erras",
      dscr = {
        "[Go 1.26+: errors.AsType] The generic errors.As.",
        "Finds the first error in err's chain of type E and returns it,",
        "typed, with ok; no target variable or & needed. Name the type the",
        "Error method is declared on: *T for a pointer receiver, as errtype makes.",
      },
    },
    fmta(
      [[
        if <>, ok := errors.AsType[*<>](err); ok {
          <>
        }
      ]],
      { i(1, "target"), i(2, "MyError"), i(0) }
    )
  ),

  s(
    {
      trig = "errtype",
      dscr = {
        "Custom error type that carries fields.",
        "Error has a pointer receiver, so return &NameError{...} and match it",
        "with errors.AsType[*NameError](err). Add Unwrap() error to expose a",
        "wrapped cause to errors.Is and errors.AsType.",
      },
    },
    fmta(
      [[
        type <>Error struct {
          <>
        }

        func (e *<>Error) Error() string {
          return <>
        }
      ]],
      { i(1, "Name"), i(2), rep(1), i(3, '"error"') }
    )
  ),

  -- Declarations -------------------------------------------------------------------

  s(
    { trig = "main", dscr = "package main and func main" },
    fmta(
      [[
        package main

        func main() {
          <>
        }
      ]],
      { i(0) }
    )
  ),

  s(
    { trig = "fn", dscr = "function" },
    fmta(
      [[
        func <>(<>) <>{
          <>
        }
      ]],
      { i(1, "name"), i(2), i(3), i(0) }
    )
  ),

  s(
    { trig = "meth", dscr = "method" },
    fmta(
      [[
        func (<> *<>) <>(<>) <>{
          <>
        }
      ]],
      { i(1, "r"), i(2, "Type"), i(3, "Name"), i(4), i(5), i(0) }
    )
  ),

  s(
    { trig = "st", dscr = "struct type" },
    fmta(
      [[
        type <> struct {
          <>
        }
      ]],
      { i(1, "Name"), i(0) }
    )
  ),

  s(
    { trig = "sti", dscr = "interface type" },
    fmta(
      [[
        type <> interface {
          <>
        }
      ]],
      { i(1, "Name"), i(0) }
    )
  ),

  s(
    { trig = "httpf", dscr = "HTTP handler function" },
    fmta(
      [[
        func <>(w http.ResponseWriter, r *http.Request) {
          <>
        }
      ]],
      { i(1, "handler"), i(2, 'fmt.Fprintf(w, "hello world")') }
    )
  ),

  s({
    trig = "httpreg",
    dscr = {
      "[Go 1.22+: method and wildcard patterns] Register a handler on a ServeMux.",
      'Patterns take a method and wildcards (Go 1.22): "GET /items/{id}",',
      'read with r.PathValue("id"). A pattern ending in / matches the',
      "whole subtree. First field: http for the default mux, or your mux.",
    },
  }, fmta([[<>.HandleFunc("<>", <>)]], { i(1, "http"), i(2, "GET /"), i(3, "handler") })),

  s({
    trig = "impl",
    dscr = {
      "Compile-time check that *Type implements Iface.",
      "Costs nothing at run time. A missing or mismatched method fails the",
      "build here, with a message naming it, instead of at a distant",
      "assignment. Use Type{} instead of (*Type)(nil) for value receivers.",
    },
  }, fmta([[var _ <> = (*<>)(nil)]], { i(1, "Iface"), i(2, "Type") })),

  s(
    {
      trig = "con",
      dscr = {
        "Constructor: func NewType(...) *Type.",
        "For a pointer to a single value, no constructor is needed since",
        "Go 1.26: new(expr) allocates and initializes, as in",
        "Timeout: new(5 * time.Second) for a *time.Duration field.",
      },
    },
    fmta(
      [[
        func New<>(<>) *<> {
          return &<>{<>}
        }
      ]],
      { i(1, "Type"), i(2), rep(1), rep(1), i(0) }
    )
  ),

  -- Control flow -------------------------------------------------------------------

  s(
    {
      trig = "forr",
      dscr = {
        "for range over a slice, array, map, string or channel.",
        "Also over an int, for i := range 10 (Go 1.22), and over an",
        "iterator function (Go 1.23). Loop variables are per-iteration since",
        "Go 1.22, so closures and goroutines can capture them safely.",
      },
    },
    fmta(
      [[
        for <>, <> := range <> {
          <>
        }
      ]],
      { i(1, "_"), i(2, "v"), i(3, "xs"), i(0) }
    )
  ),

  s(
    {
      trig = "ifok",
      dscr = {
        "Comma-ok map lookup: the body runs only when the key is present.",
        "A missing key yields the zero value with ok false, so ok is what",
        "tells an absent key from a stored zero.",
      },
    },
    fmta(
      [[
        if <>, ok := <>[<>]; ok {
          <>
        }
      ]],
      { i(1, "v"), i(2, "m"), i(3, "k"), i(0) }
    )
  ),

  s(
    {
      trig = "ifty",
      dscr = {
        "Comma-ok type assertion: the body runs only when x holds a T.",
        "For errors use erras instead: an assertion misses an error that",
        "has been wrapped.",
      },
    },
    fmta(
      [[
        if <>, ok := <>.(<>); ok {
          <>
        }
      ]],
      { i(1, "v"), i(2, "x"), i(3, "T"), i(0) }
    )
  ),

  -- Function literals (triggers start with fli) ------------------------------------

  s(
    { trig = "fli", dscr = "function literal, to pass as an argument" },
    fmta(
      [[
        func(<>) <>{
          <>
        }
      ]],
      { i(1), i(2), i(0) }
    )
  ),

  s(
    {
      trig = "fligo",
      dscr = {
        "Goroutine running a function literal.",
        "Nothing waits for it: use gowg or goerrg when the caller must wait.",
        "Capturing loop variables is safe (per-iteration since Go 1.22).",
      },
    },
    fmta(
      [[
        go func() {
          <>
        }()
      ]],
      { i(0) }
    )
  ),

  s(
    {
      trig = "flicall",
      dscr = {
        "Function literal called where it is written: func() { ... }().",
        "Main use: a defer per loop iteration. defer runs when the enclosing",
        "function returns, so a defer f.Close() in a plain loop body keeps",
        "every file open until then; inside this literal it runs each pass.",
      },
    },
    fmta(
      [[
        func() {
          <>
        }()
      ]],
      { i(0) }
    )
  ),

  s(
    {
      trig = "fliclos",
      dscr = {
        "Function returning a closure over local state.",
        "The returned literal keeps n alive between calls, and each call of",
        "Counter() starts a fresh n. A struct with methods is the",
        "alternative once there is more than one operation. Not safe for",
        "concurrent calls without a mutex.",
      },
    },
    fmta(
      [[
        func <>() func() <> {
          <> := <>
          return func() <> {
            <>
            return <>
          }
        }
      ]],
      { i(1, "Counter"), i(2, "int"), i(3, "n"), i(4, "0"), rep(2), i(0), rep(3) }
    )
  ),

  s(
    {
      trig = "fliadapt",
      dscr = {
        "Adapter: a func type with a method, like http.HandlerFunc.",
        "Lets a plain function satisfy a one-method interface:",
        "var c Checker = CheckFunc(func() error { return ping() }).",
        "Name the method after the interface's, and pass the args through.",
      },
    },
    fmta(
      [[
        type <>Func func(<>) <>

        func (f <>Func) <>(<>) <> {
          return f(<>)
        }
      ]],
      { i(1, "Check"), i(2), i(3, "error"), rep(1), i(4, "Check"), rep(2), rep(3), i(5) }
    )
  ),

  s(
    {
      trig = "flisort",
      dscr = {
        "[Go 1.21+: slices, cmp] Sort a slice in place with a comparator literal.",
        "The comparator returns <0, 0 or >0; cmp.Compare does it for any",
        "ordered type, floats' NaN included. Break ties with cmp.Or:",
        "cmp.Or(cmp.Compare(a.X, b.X), strings.Compare(a.Y, b.Y)).",
        "slices.SortStableFunc keeps equal elements in their order.",
      },
    },
    fmta(
      [[
        slices.SortFunc(<>, func(a, b <>) int {
          return cmp.Compare(a.<>, b.<>)
        })
      ]],
      { i(1, "xs"), i(2, "T"), i(3, "Field"), rep(3) }
    )
  ),

  s(
    {
      trig = "flirl",
      dscr = {
        "HTTP middleware: wraps a handler in another.",
        "Code before next.ServeHTTP sees the request, code after it runs",
        'once the response is written. Wrap with mux.Handle("/",',
        "logging(h)); when nesting, the outermost sees the request first.",
      },
    },
    fmta(
      [[
        func <>(next http.Handler) http.Handler {
          return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
            <>
            next.ServeHTTP(w, r)
          })
        }
      ]],
      { i(1, "logging"), i(0) }
    )
  ),

  s(
    {
      trig = "fliopt",
      dscr = {
        "Functional option: With... returns a literal that sets a field.",
        "NewClient(addr string, opts ...Option) builds a *Client with",
        "defaults, then runs each opt on it, so callers name only what they",
        "change. Keep the type Option line once; delete it on later uses.",
      },
    },
    fmta(
      [[
        type Option func(*<>)

        func With<>(v <>) Option {
          return func(c *<>) { c.<> = v }
        }
      ]],
      { i(1, "Client"), i(2, "Timeout"), i(3, "time.Duration"), rep(1), rep(2) }
    )
  ),

  s(
    {
      trig = "flirec",
      dscr = {
        "Deferred recover: turns a panic into an error.",
        "recover works only when called directly in a deferred function.",
        "Setting err needs a named result, func f() (err error); without one",
        "the panic is silently swallowed. Recover at a boundary (a request,",
        "a job), not in every function.",
      },
    },
    fmta(
      [[
        defer func() {
          if r := recover(); r != nil {
            <>
          }
        }()
      ]],
      { i(1, 'err = fmt.Errorf("recovered: %v", r)') }
    )
  ),

  s(
    {
      trig = "flitime",
      dscr = {
        "Time the rest of the function.",
        "The literal delays time.Since until return. Without it,",
        "defer log.Printf(..., time.Since(start)) evaluates its arguments",
        "at the defer statement and always logs about 0s.",
      },
    },
    fmta(
      [[
        start := time.Now()
        defer func() { <> }()
      ]],
      { i(1, 'log.Printf("took %v", time.Since(start))') }
    )
  ),

  s(
    {
      trig = "flimap",
      dscr = {
        "Dispatch table: a map from a name to a function literal.",
        "Replaces a switch when cases are added or looked up at run time.",
        "The return line assumes the function returns only an error.",
      },
    },
    fmta(
      [[
        ops := map[string]func(){
          "<>": func() { <> },
        }
        op, ok := ops[<>]
        if !ok {
          return fmt.Errorf("unknown op %q", <>)
        }
        op()
      ]],
      { i(1, "set"), i(2), i(3, "name"), rep(3) }
    )
  ),

  s(
    {
      trig = "flirecur",
      dscr = {
        "Recursive function literal, declared then assigned.",
        "A literal cannot refer to the name its own := introduces, so",
        "declare var walk func(...) first, then assign; the body calls walk.",
        "Use when the helper only makes sense inside one function.",
      },
    },
    fmta(
      [[
        var <> func(<>)
        <> = func(<>) {
          <>
        }
        <>(<>)
      ]],
      { i(1, "walk"), i(2, "n *Node"), rep(1), rep(2), i(3), rep(1), i(4, "root") }
    )
  ),

  s(
    {
      trig = "fliiter",
      dscr = {
        "[Go 1.23+: iter.Seq] Range-over-func iterator: for v := range All() { }.",
        "The loop body arrives as yield. Return as soon as yield returns",
        "false (the loop broke); calling yield again after that panics.",
        "Use iter.Seq2[K, V] and yield(k, v) for pairs.",
      },
    },
    fmta(
      [[
        func <>(<>) iter.Seq[<>] {
          return func(yield func(<>) bool) {
            for <> {
              if !yield(<>) {
                return
              }
            }
          }
        }
      ]],
      { i(1, "All"), i(2), i(3, "T"), rep(3), i(4, "_, v := range xs"), i(5, "v") }
    )
  ),

  -- Concurrency (triggers start with go) --------------------------------------------

  s(
    {
      trig = "gowg",
      dscr = {
        "[Go 1.25+: sync.WaitGroup.Go] WaitGroup with wg.Go.",
        "wg.Go(f) replaces wg.Add(1) + go + defer wg.Done(); wg.Wait blocks",
        "until every f returns. Needs no error handling: use goerrg when the",
        "funcs return errors.",
      },
    },
    fmta(
      [[
        var wg sync.WaitGroup
        wg.Go(func() {
          <>
        })
        wg.Wait()
      ]],
      { i(0) }
    )
  ),

  s(
    {
      trig = "gosel",
      dscr = {
        "select on a channel or ctx.Done, whichever is ready first.",
        "The ctx.Done return is built from the enclosing function's results,",
        "returning ctx.Err(). Add a default case to make it non-blocking.",
      },
    },
    fmta(
      [[
        select {
        case <<-ctx.Done():
          <>
        case <> := <<-<>:
          <>
        }
      ]],
      { d(3, error_return(false, "ctx.Err()")), i(1, "v"), i(2, "ch"), i(0) }
    )
  ),

  s(
    {
      trig = "golock",
      dscr = {
        "Lock and deferred Unlock.",
        "The lock is held until the function returns, so keep the function",
        "short. Pass mutex-holding structs by pointer: copying one copies",
        "the lock (go vet copylocks).",
      },
    },
    fmta(
      [[
        <>.Lock()
        defer <>.Unlock()
      ]],
      { i(1, "mu"), rep(1) }
    )
  ),

  s(
    {
      trig = "goctx",
      dscr = {
        "context with a timeout, and a deferred cancel.",
        "Always defer cancel: it releases the timer when the work finishes",
        "early (go vet lostcancel). In tests start from t.Context(), in main",
        "from context.Background().",
      },
    },
    fmta(
      [[
        ctx, cancel := context.WithTimeout(<>, <>)
        defer cancel()
      ]],
      { i(1, "ctx"), i(2, "5*time.Second") }
    )
  ),

  s(
    {
      trig = "goerrg",
      dscr = {
        "errgroup: goroutines that return errors.",
        "Import golang.org/x/sync/errgroup. Wait returns the first non-nil",
        "error, and the derived ctx is cancelled as soon as one func fails,",
        "so the others can stop. g.SetLimit(n) caps how many run at once.",
      },
    },
    fmta(
      [[
        g, ctx := errgroup.WithContext(ctx)
        g.Go(func() error {
          <>
          return nil
        })
        if err := g.Wait(); err != nil {
          <>
        }
      ]],
      { i(1), d(2, error_return(false)) }
    )
  ),

  s(
    {
      trig = "gotick",
      dscr = {
        "Ticker loop that stops when ctx is cancelled.",
        "Since Go 1.23 an unstopped Ticker is still collected, and since",
        "Go 1.27 its channel is always unbuffered, so no stale tick arrives",
        "after Stop or Reset. The deferred Stop is still the clear form.",
      },
    },
    fmta(
      [[
        ticker := time.NewTicker(<>)
        defer ticker.Stop()
        for {
          select {
          case <<-ctx.Done():
            <>
          case <<-ticker.C:
            <>
          }
        }
      ]],
      { i(1, "time.Second"), d(2, error_return(false, "ctx.Err()")), i(0) }
    )
  ),

  s(
    {
      trig = "gowork",
      dscr = {
        "[Go 1.25+: sync.WaitGroup.Go] Worker pool: N workers ranging over one jobs channel.",
        "close(jobs) ends each worker's range loop, then wg.Wait returns.",
        "jobs is unbuffered, so the producer moves at the workers' pace.",
        "Collect results through a second channel or a slice by index.",
      },
    },
    fmta(
      [[
        jobs := make(chan <>)
        var wg sync.WaitGroup
        for range <> {
          wg.Go(func() {
            for job := range jobs {
              <>
            }
          })
        }
        for _, j := range <> {
          jobs <<- j
        }
        close(jobs)
        wg.Wait()
      ]],
      { i(1, "int"), i(2, "4"), i(0), i(3, "items") }
    )
  ),

  s(
    {
      trig = "gosig",
      dscr = {
        "Context cancelled on Ctrl-C or SIGTERM.",
        "stop restores default handling, so a second Ctrl-C kills at once.",
        "Since Go 1.26 the cancel cause names the signal: read it with",
        "context.Cause(ctx). Imports: os, os/signal, syscall.",
      },
    },
    fmta(
      [[
        ctx, stop := signal.NotifyContext(context.Background(), <>)
        defer stop()
      ]],
      { i(1, "os.Interrupt, syscall.SIGTERM") }
    )
  ),

  -- Tests (triggers start with t) -----------------------------------------------------

  s(
    { trig = "test", dscr = "test function" },
    fmta(
      [[
        func Test<>(t *testing.T) {
          <>
        }
      ]],
      { i(1, "Name"), i(0) }
    )
  ),

  s(
    {
      trig = "tbt",
      dscr = {
        "Table-driven test; each case runs as a named subtest.",
        "Run one case with go test -run 'TestName/case_name' (spaces become",
        "_). Loop variables are per-iteration since Go 1.22, so calling",
        "t.Parallel() inside t.Run is safe without tt := tt.",
      },
    },
    fmta(
      [[
        tests := []struct {
          name string
          <>
        }{
          {
            name: "<>",
          },
        }

        for _, tt := range tests {
          t.Run(tt.name, func(t *testing.T) {
            <>
          })
        }
      ]],
      { i(1), i(2), i(0) }
    )
  ),

  s(
    {
      trig = "tbench",
      dscr = {
        "[Go 1.24+: testing.B.Loop] Benchmark with b.Loop.",
        "b.Loop times only the loop, so setup above it is excluded, and keeps",
        "the body from being optimized away. Since Go 1.26 it no longer",
        "blocks inlining. Replaces for i := 0; i < b.N; i++.",
      },
    },
    fmta(
      [[
        func Benchmark<>(b *testing.B) {
          for b.Loop() {
            <>
          }
        }
      ]],
      { i(1, "Name"), i(0) }
    )
  ),

  s(
    {
      trig = "tcmp",
      dscr = {
        "Compare with cmp.Diff from github.com/google/go-cmp/cmp.",
        "Not the standard library's cmp package. Prints a -want +got diff.",
        "Unexported fields need cmp.AllowUnexported or cmpopts options.",
      },
    },
    fmta(
      [[
        if diff := cmp.Diff(<>, <>); diff != "" {
          t.Errorf("<> mismatch (-want +got):\n%s", diff)
        }
      ]],
      { i(1, "want"), i(2, "got"), i(3, "result") }
    )
  ),

  s(
    {
      trig = "th",
      dscr = {
        "Test helper: t.Helper() makes a failure report the caller's line",
        "instead of a line inside this function.",
      },
    },
    fmta(
      [[
        func <>(t *testing.T<>) {
          t.Helper()
          <>
        }
      ]],
      { i(1, "helper"), i(2), i(0) }
    )
  ),

  s({
    trig = "tctx",
    dscr = {
      "[Go 1.24+: testing.T.Context] A context cancelled just before the test's",
      "Cleanup functions run. Replaces context.WithCancel(...) plus a",
      "deferred cancel in tests (go fix testingcontext).",
    },
  }, t "ctx := t.Context()"),

  s(
    {
      trig = "tfuzz",
      dscr = {
        "Fuzz test: f.Add seeds the corpus, and its arguments must match",
        "the fuzz function's parameters after t, in order and type.",
        "Run with go test -fuzz=FuzzName; failing inputs are saved under",
        "testdata/fuzz and rerun by plain go test.",
      },
    },
    fmta(
      [[
        func Fuzz<>(f *testing.F) {
          f.Add(<>)
          f.Fuzz(func(t *testing.T, <>) {
            <>
          })
        }
      ]],
      { i(1, "Name"), i(2, '"seed"'), i(3, "in string"), i(0) }
    )
  ),

  s(
    {
      trig = "tex",
      dscr = {
        "Example function: go test runs it and compares stdout with the",
        "// Output: comment; go doc shows it beside the API. Use",
        "// Unordered output: for map order. Without an Output comment it",
        "compiles but does not run. go doc -ex lists examples (Go 1.27).",
      },
    },
    fmta(
      [[
        func Example<>() {
          <>
          // Output:
          // <>
        }
      ]],
      { i(1, "Name"), i(2), i(0) }
    )
  ),

  -- Debugging (triggers start with dbg) -----------------------------------------------

  s({ trig = "dbgpf", dscr = "fmt.Printf a value" }, fmta([[fmt.Printf("<>: %v\n", <>)]], { rep(1), i(1, "v") })),

  s({ trig = "dbg", dscr = "loud debug marker" }, t 'fmt.Println("!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!! HERE")'),

  s({
    trig = "dbgslog",
    dscr = {
      "[Go 1.21+: log/slog] Structured log line on the default slog logger.",
      'Key-value pairs follow the message: slog.Info("saved", "id", id).',
      'slog.With("req", id) returns a logger that adds the pair to every',
      "line; slog.SetDefault changes where output goes.",
    },
  }, fmta([[slog.Info("<>", "<>", <>)]], { i(1, "msg"), i(2, "key"), i(3, "v") })),
}
