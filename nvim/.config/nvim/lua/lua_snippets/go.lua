-- Go snippets. These are the only Go snippets loaded: friendly-snippets' go.json is
-- excluded in init.lua and go.nvim's set is off (luasnip = false in go_plugins.lua).
--
-- The expansions target Go 1.27 and are written in its idioms: go vet and every go fix
-- modernizer of go1.27.1 leave them unchanged. A snippet whose code needs a release
-- newer than Go 1.20 ends its dscr with [Go 1.N+: feature], the release that added
-- the feature it uses. In a module whose go directive is older, the build fails, except
-- the [Go 1.22+] ServeMux pattern: an older Go reads it as a host and never matches.
--
-- A dscr reads like godoc: the first line starts with the trigger and says what the
-- snippet does, in one sentence. When to use it, an example and the pitfalls follow.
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
  -- Errors (triggers start with err) ------------------------------------------------

  s(
    {
      trig = "errif",
      dscr = {
        "errif returns early when err is not nil.",
        "It writes the return line for the function you are in: a zero value",
        "for each result, and err for the error. In func main it calls",
        "log.Fatal(err) instead.",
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
        "errifw returns early when err is not nil, and adds a message to it.",
        'The message says what failed: fmt.Errorf("open config: %w", err).',
        "%w keeps the original error inside, so erris and erras still find it.",
        "In func main it calls log.Fatalf instead.",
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
        "errcall calls a function and returns early if it fails.",
        "Use it when the call returns only an error:",
        "  if err := save(); err != nil {",
        "This err exists only inside the if, so it cannot clash with another.",
        "The return line is written for you, as in errif.",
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
      "errsent declares an error that callers can check for (a sentinel error).",
      '  var ErrNotFound = errors.New("not found")',
      "Callers check for it with erris. Start the name with Err, and keep",
      "the message lowercase, with no period at the end.",
    },
  }, fmta([[var Err<> = errors.New("<>")]], { i(1, "NotFound"), i(2, "not found") })),

  s(
    {
      trig = "erris",
      dscr = {
        "erris checks whether err is one specific error.",
        "  if errors.Is(err, ErrNotFound) {",
        "It also finds an error wrapped inside another, which == misses.",
        "To check for a type of error instead, use erras.",
      },
    },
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
        "erras checks whether err is one type of error, and lets you read its fields.",
        "  if target, ok := errors.AsType[*MyError](err); ok {",
        "Inside the if, target is that error, so target.Field works. It also",
        "finds an error wrapped inside another. Keep the * for types made",
        "with errtype.",
        "[Go 1.26+: errors.AsType]",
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
        "errtype declares an error type that carries extra data in its fields.",
        "Return it as &NameError{...}. Callers read the fields with erras.",
        "If it holds another error, add an Unwrap() error method, so that",
        "erris and erras can find that one too.",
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

  s(
    {
      trig = "errrec",
      dscr = {
        "errrec turns a panic into an error, so the program keeps running.",
        "The function needs a named error result: func f() (err error).",
        "Without one, the caller never learns about the panic. Use it around",
        "one request or one job, not in every function.",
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

  -- Declarations --------------------------------------------------------------------

  s(
    { trig = "main", dscr = "main starts a program: package main and an empty func main." },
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
    { trig = "fn", dscr = "fn declares a function." },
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
    { trig = "meth", dscr = "meth declares a method: a function that belongs to a type." },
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
    { trig = "st", dscr = "st declares a struct type." },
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
    { trig = "sti", dscr = "sti declares an interface type: a list of methods a type must have." },
    fmta(
      [[
        type <> interface {
          <>
        }
      ]],
      { i(1, "Name"), i(0) }
    )
  ),

  s({
    trig = "impl",
    dscr = {
      "impl makes the build fail if a type does not satisfy an interface.",
      "  var _ Iface = (*Type)(nil)",
      "Without it, a missing method is reported later, wherever the type is",
      "used. It costs nothing at run time. To check the plain value instead",
      "of the pointer, write Type{} in place of (*Type)(nil).",
    },
  }, fmta([[var _ <> = (*<>)(nil)]], { i(1, "Iface"), i(2, "Type") })),

  s(
    {
      trig = "con",
      dscr = {
        "con writes a constructor: a function that returns a type ready to use.",
        "  func NewType() *Type {",
        "Write one when a field needs setting up first, such as a map. If the",
        "empty struct already works, callers can use &Type{} instead.",
        "For a pointer to one value, new(5 * time.Second) is enough (Go 1.26).",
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

  s(
    {
      trig = "conmap",
      dscr = {
        "conmap declares a struct with a map field, and the constructor for it.",
        "The constructor makes the map, because writing to a nil map panics.",
        "A slice field needs no constructor: append works on a nil slice.",
      },
    },
    fmta(
      [[
        type <> struct {
          <> map[<>]<>
        }

        func New<>() *<> {
          return &<>{<>: make(map[<>]<>)}
        }
      ]],
      {
        i(1, "Type"),
        i(2, "items"),
        i(3, "string"),
        i(4, "string"),
        rep(1),
        rep(1),
        rep(1),
        rep(2),
        rep(3),
        rep(4),
      }
    )
  ),

  s(
    {
      trig = "conopt",
      dscr = {
        "conopt adds optional settings to a constructor (as functional options).",
        "Callers pass only the settings they want to change:",
        '  NewClient("host", WithTimeout(time.Second))',
        "Write one With... function per setting. The constructor takes",
        "opts ...Option, fills in its defaults, then applies each option:",
        "  for _, opt := range opts { opt(c) }",
        "For a second setting, delete the repeated type Option line.",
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

  -- Maps (triggers start with map) --------------------------------------------------

  s({
    trig = "mapi",
    dscr = {
      "mapi instantiates an empty map, ready to write to.",
      "  m := make(map[string]int)",
      "If you know how many entries are coming, make(map[K]V, n) saves work.",
      "To start with entries in it, use mapv. Looping over a map visits the",
      "keys in random order.",
    },
  }, fmta([[<> := make(map[<>]<>)]], { i(1, "m"), i(2, "string"), i(3, "int") })),

  s({
    trig = "mapd",
    dscr = {
      "mapd declares a map without creating it.",
      "  var m map[string]int",
      "m is nil: reading from it is safe, but writing to it panics. Assign",
      "a map first, with make or a literal.",
    },
  }, fmta([[var <> map[<>]<>]], { i(1, "m"), i(2, "string"), i(3, "int") })),

  s(
    {
      trig = "mapv",
      dscr = {
        "mapv creates a map that already has values in it.",
        '  m := map[string]int{"key": 1}',
        "Over several lines, every entry ends in a comma, even the last one.",
        "Writing the same constant key twice fails the build.",
      },
    },
    fmta(
      [[
        <> := map[<>]<>{
          <>: <>,<>
        }
      ]],
      { i(1, "m"), i(2, "string"), i(3, "int"), i(4, '"key"'), i(5, "1"), i(0) }
    )
  ),

  -- Slices --------------------------------------------------------------------------

  s(
    {
      trig = "sort",
      dscr = {
        "sort sorts a slice by a field, changing the slice itself.",
        "For largest first, swap a and b. To break ties, add a second field:",
        "  cmp.Or(cmp.Compare(a.X, b.X), cmp.Compare(a.Y, b.Y))",
        "slices.SortStableFunc keeps equal elements in their original order.",
        "[Go 1.21+: slices, cmp] [Go 1.22+: cmp.Or]",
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

  -- HTTP (triggers start with http) -------------------------------------------------

  s(
    {
      trig = "httpf",
      dscr = {
        "httpf declares an HTTP handler: the function that answers a request.",
        "Read the request from r, and write the response to w.",
        "Connect it to a path with httpreg.",
      },
    },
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
      "httpreg adds a route: it sends matching requests to a handler.",
      '  mux.HandleFunc("GET /users/{id}", handler)',
      'The handler reads {id} with r.PathValue("id"). A path that ends in /',
      "also matches everything under it. First field: your router, or http",
      "for Go's default one.",
      "[Go 1.22+: method and wildcard patterns]",
    },
  }, fmta([[<>.HandleFunc("<>", <>)]], { i(1, "http"), i(2, "GET /"), i(3, "handler") })),

  s(
    {
      trig = "httpmux",
      dscr = {
        "httpmux creates a router with one route, and starts an HTTP server.",
        "Put it inside main. Add other routes above ListenAndServe, because",
        "nothing after it runs while the server is up.",
        'The handler reads {id} with r.PathValue("id").',
        "GET / matches every GET path; GET /{$} matches only the homepage.",
        "[Go 1.22+: method and wildcard patterns]",
      },
    },
    fmta(
      [[
        mux := http.NewServeMux()
        mux.HandleFunc("<>", <>)
        <>
        log.Fatal(http.ListenAndServe("<>", mux))
      ]],
      { i(1, "GET /users/{id}"), i(2, "handler"), i(3), i(4, "localhost:8080") }
    )
  ),

  s(
    {
      trig = "httpmw",
      dscr = {
        "httpmw writes HTTP middleware: code that runs around every request.",
        "Use it for things all routes need, such as logging or a login check.",
        "Code above next.ServeHTTP runs before the handler; code below it runs",
        "after. To apply it, wrap the router:",
        '  http.ListenAndServe("localhost:8080", logging(mux))',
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

  -- Feature packages (triggers start with feat) -------------------------------------

  -- feath, feats and featm expand to three files that build together: one package per
  -- feature, and the main that wires the features into a server.
  s(
    {
      trig = "feath",
      dscr = {
        "feath writes the HTTP endpoints for one feature.",
        "File: internal/users/handler.go. Needs feats in the same folder.",
        "Each handler reads the request, calls the service and writes the",
        "response. For a new endpoint, add a route in Register, then write its",
        "method.",
        "[Go 1.22+: method and wildcard patterns]",
      },
    },
    fmta(
      [[
        package <>

        import (
          "encoding/json"
          "net/http"
        )

        type Handler struct {
          service *Service
        }

        func NewHandler(s *Service) *Handler {
          return &Handler{service: s}
        }

        func (h *Handler) Register(mux *http.ServeMux) {
          mux.HandleFunc("GET /<>/{id}", h.get)
          mux.HandleFunc("POST /<>", h.create)<>
        }

        func (h *Handler) get(w http.ResponseWriter, r *http.Request) {
          v, err := h.service.Get(r.Context(), r.PathValue("id"))
          if err != nil {
            http.Error(w, "not found", http.StatusNotFound)
            return
          }
          writeJSON(w, http.StatusOK, v)
        }

        func (h *Handler) create(w http.ResponseWriter, r *http.Request) {
          v, err := h.service.Create(r.Context(), r.FormValue("name"))
          if err != nil {
            http.Error(w, err.Error(), http.StatusBadRequest)
            return
          }
          writeJSON(w, http.StatusCreated, v)
        }

        func writeJSON(w http.ResponseWriter, status int, v any) {
          w.Header().Set("Content-Type", "application/json")
          w.WriteHeader(status)
          json.NewEncoder(w).Encode(v)
        }
      ]],
      { i(1, "users"), rep(1), rep(1), i(0) }
    )
  ),

  s(
    {
      trig = "feats",
      dscr = {
        "feats writes the business logic for one feature: its data and its rules.",
        "File: internal/users/service.go. The feath handlers call it.",
        "Nothing here knows about HTTP, so tests can call it directly.",
        "Get and Create are placeholders that save nothing: replace them with",
        "real code. To use a database, pass it to NewService.",
      },
    },
    fmta(
      [[
        package <>

        import (
          "context"
          "errors"
        )

        type <> struct {
          ID   string `json:"id"`
          Name string `json:"name"`
        }

        type Service struct{}

        func NewService() *Service {
          return &Service{}
        }

        func (s *Service) Get(ctx context.Context, id string) (<>, error) {
          return <>{ID: id}, nil
        }

        func (s *Service) Create(ctx context.Context, name string) (<>, error) {
          if name == "" {
            return <>{}, errors.New("name is required")
          }
          return <>{ID: "1", Name: name}, nil
        }
      ]],
      { i(1, "users"), i(2, "User"), rep(2), rep(2), rep(2), rep(2), rep(2) }
    )
  ),

  s(
    {
      trig = "featm",
      dscr = {
        "featm writes the main.go that plugs the features in and starts the server.",
        "File: cmd/server/main.go. Needs feath and feats for each feature.",
        "First field: the module path, from the first line of go.mod.",
        "For another feature, add its import and one more Register line.",
      },
    },
    fmta(
      [[
        package main

        import (
          "log"
          "net/http"

          "<>/internal/<>"
        )

        func main() {
          mux := http.NewServeMux()

          <>.NewHandler(<>.NewService()).Register(mux)<>

          log.Fatal(http.ListenAndServe("<>", mux))
        }
      ]],
      { i(1, "myapp"), i(2, "users"), rep(2), rep(2), i(3), i(4, "localhost:8080") }
    )
  ),

  -- Control flow --------------------------------------------------------------------

  s(
    {
      trig = "forr",
      dscr = {
        "forr loops over a slice, array, map, string or channel.",
        "For a channel, or to count with for i := range 10 (Go 1.22), keep",
        "only one variable. Each pass gets its own copy of the variables",
        "(Go 1.22), so goroutines can use them safely.",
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
      trig = "foriter",
      dscr = {
        "foriter writes a function that callers can loop over (an iterator).",
        "  for v := range All() {",
        "Call yield once for each value. It returns false when the caller",
        "leaves the loop: return right away, because calling it again panics.",
        "For pairs, use iter.Seq2[K, V] and yield(k, v).",
        "[Go 1.23+: iter.Seq]",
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

  s(
    {
      trig = "ifok",
      dscr = {
        "ifok looks up a key in a map, and runs the body only if it is there.",
        "  if v, ok := m[k]; ok {",
        "A missing key gives you the zero value, so ok is how you tell a",
        "missing key from a stored 0.",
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
        "ifty checks whether an interface value holds one type (with a type assertion).",
        "  if v, ok := x.(T); ok {",
        "Inside the if, v has that type. Without ok, the wrong type panics.",
        "For errors use erras, which also finds wrapped ones.",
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

  -- Function literals (triggers start with fli) -------------------------------------

  s(
    { trig = "fli", dscr = "fli writes a function with no name, to pass as an argument." },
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
      trig = "flicall",
      dscr = {
        "flicall writes a function with no name, and calls it right there.",
        "Main use: running a defer on every pass of a loop. defer waits for",
        "the function to return, so in a plain loop f.Close() leaves every",
        "file open until the end. Inside this one, each file closes in turn.",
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
        "fliclos writes a function that returns a function with memory (a closure).",
        "  next := Counter()",
        "Every call to next() sees n as the last call left it. Calling",
        "Counter() again starts a separate n. If you need more than one",
        "operation, use a struct with methods. Add a mutex if goroutines",
        "share it.",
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
        "fliadapt lets a plain function stand in for an interface (as an adapter).",
        "For an interface Checker with one method, Check() error:",
        "  var c Checker = CheckFunc(func() error { return ping() })",
        "Without it, you would declare a struct just to hold that method.",
        "Name the method after the interface's. http.HandlerFunc works this way.",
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
      trig = "flimap",
      dscr = {
        "flimap runs a function picked by name (from a dispatch table).",
        "Use it in place of a long switch, or when names are added at run time.",
        "An unknown name returns an error, so the function you put this in",
        "must return only an error.",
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
        "flirecur writes a recursive function inside another function.",
        "It calls itself. Use it for a helper that only one function needs, as",
        "when walking a tree. The var line comes first because the body can only",
        "use a name that already exists.",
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

  -- Concurrency (triggers start with go) --------------------------------------------

  s(
    {
      trig = "gofn",
      dscr = {
        "gofn starts a goroutine: code that runs alongside the rest.",
        "Nothing waits for it, and it dies when main returns. To wait for it,",
        "use gowg, or goerrg if the work can fail.",
        "Using loop variables inside it is safe (Go 1.22).",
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
      trig = "gowg",
      dscr = {
        "gowg runs goroutines and waits for all of them (with a WaitGroup).",
        "Call wg.Go once per goroutine. wg.Wait blocks until they all return.",
        "If the work can fail, use goerrg.",
        "[Go 1.25+: sync.WaitGroup.Go]",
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
        "gosel waits for a channel or a cancelled ctx, whichever is first (with select).",
        "If ctx is cancelled, it returns ctx.Err(), with the return line",
        "written for you. To check without waiting, add a default case.",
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
        "golock locks a mutex until the function returns.",
        "One goroutine at a time gets past Lock, so keep the function short.",
        "Pass a struct that holds a mutex by pointer: a copy gets its own lock,",
        "which protects nothing.",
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
        "goctx puts a time limit on work (with a context timeout).",
        "Pass ctx to the calls it should limit. Keep the defer cancel() line:",
        "it frees the timer when the work finishes early.",
        "First field: the ctx you already have, context.Background() in main,",
        "or t.Context() in a test.",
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
        "goerrg runs goroutines that can fail, and gives you the first error (with errgroup).",
        "When one fails, ctx is cancelled so that the others can stop.",
        "g.SetLimit(n) caps how many run at once.",
        "Import golang.org/x/sync/errgroup, which is not in the standard library.",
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
        "gotick runs code at a regular interval until ctx is cancelled (with a ticker).",
        "The first run comes after one full interval, not right away.",
        "If a run takes longer than the interval, the missed ticks are dropped.",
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
        "gowork shares jobs among a fixed number of goroutines (as a worker pool).",
        "Each worker takes the next job as soon as it is free. close(jobs)",
        "tells them there are no more, and wg.Wait waits for the last ones.",
        "To collect results, send them on a second channel.",
        "[Go 1.25+: sync.WaitGroup.Go]",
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
        "gosig cancels ctx on Ctrl-C or SIGTERM, for a clean shutdown.",
        "Put it in main and pass ctx to the work that should stop. SIGTERM is",
        "how the system asks a program to quit. Once stop() has run, Ctrl-C",
        "kills the program as usual. context.Cause(ctx) names the signal",
        "(Go 1.26). Imports: os, os/signal, syscall.",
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

  -- Tests (triggers start with t) ---------------------------------------------------

  s(
    {
      trig = "test",
      dscr = {
        "test declares a test function.",
        "t.Errorf reports a failure and carries on; t.Fatalf stops the test.",
      },
    },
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
        "tbt runs the same test on a list of cases (as a table-driven test).",
        "Put it inside a test function. Each case has a name and is reported",
        "separately. To run only one, with spaces in its name written as _:",
        "  go test -run 'TestName/case_name'",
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
        "tbench measures how fast code runs (with a benchmark).",
        "Put the code to measure inside the loop. Setup above the loop is not",
        "counted. Run it with go test -bench=.",
        "[Go 1.24+: testing.B.Loop]",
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
        "tcmp compares two values in a test, and prints what differs.",
        "Lines with - are what you wanted; lines with + are what you got.",
        "Import github.com/google/go-cmp/cmp, not the standard cmp package.",
        "Structs with unexported fields also need cmp.AllowUnexported.",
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
        "th declares a test helper: a function that several tests share.",
        "t.Helper() makes a failure point at the test that called it, not at a",
        "line in here.",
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
      "tctx gets a context that is cancelled when the test ends.",
      "Pass it to the code you are testing. The cancel comes just before the",
      "test's Cleanup functions run.",
      "[Go 1.24+: testing.T.Context]",
    },
  }, t "ctx := t.Context()"),

  s(
    {
      trig = "tfuzz",
      dscr = {
        "tfuzz tries generated inputs to find one that breaks your code (with a fuzz test).",
        "f.Add gives it an example input to start from. Its arguments must",
        "match the ones after t, in order and type. Run it with:",
        "  go test -fuzz=FuzzName",
        "A failing input is saved under testdata/fuzz, and plain go test",
        "tries it again from then on.",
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
        "tex writes an example that shows in the docs and is checked by go test.",
        "go test compares what it prints with the // Output: comment. If the",
        "order can change, use // Unordered output: instead. With neither",
        "comment, it compiles but never runs.",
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

  -- Debugging (triggers start with dbg) ---------------------------------------------

  s(
    { trig = "dbgpf", dscr = "dbgpf prints a value and its name (with fmt.Printf)." },
    fmta([[fmt.Printf("<>: %v\n", <>)]], { rep(1), i(1, "v") })
  ),

  s(
    { trig = "dbg", dscr = "dbg prints a loud HERE line, to show that the code got this far." },
    t 'fmt.Println("!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!! HERE")'
  ),

  s({
    trig = "dbgslog",
    dscr = {
      "dbgslog logs a message with named values (as structured logging with slog).",
      '  slog.Info("saved", "id", id)',
      'slog.With("req", id) returns a logger that adds that pair to every',
      "line. slog.SetDefault changes where the output goes.",
      "[Go 1.21+: log/slog]",
    },
  }, fmta([[slog.Info("<>", "<>", <>)]], { i(1, "msg"), i(2, "key"), i(3, "v") })),

  s(
    {
      trig = "dbgtime",
      dscr = {
        "dbgtime logs how long a function took.",
        "Put it at the top of the function. Keep the func() wrapper: without",
        "it, time.Since runs right away and always reports about 0s.",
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
}
