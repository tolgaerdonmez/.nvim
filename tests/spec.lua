-- Navigation, highlighting and editing. Run by tests/run.sh.
local driver = dofile(vim.fs.dirname(arg[0]) .. "/driver.lua")
local screen, lua, wait, keys, type_slowly = driver.screen, driver.lua, driver.wait, driver.keys, driver.type_slowly
local start, stop, test, at, here = driver.start, driver.stop, driver.test, driver.at, driver.here
local position, expect_position, go_to = driver.position, driver.expect_position, driver.go_to
local wait_for_server, picker, choose = driver.wait_for_server, driver.picker, driver.choose
local expect_items, close_picker, windows = driver.expect_items, driver.close_picker, driver.windows
local fixtures, directory = driver.fixtures, driver.directory

-- { file, text, capture on the first character of that text }
local highlighting = {
  typescript = {
    { "src/shapes.ts", "class Circle", "keyword" },
    { "src/shapes.ts", "Circle", "type" },
    { "src/shapes.ts", "describeShape", "function" },
    { "src/shapes.ts", '"circle"', "string" },
    { "src/Badge.tsx", "span", "tag" },
    { "src/Badge.tsx", "return", "keyword" },
    { "tsconfig.json", "true", "boolean" },
    -- SQL inside a string: the part of the syntax that comes from another language.
    { "src/report.ts", "SELECT", "keyword" },
  },
  javascript = {
    { "src/cart.js", "computeTotal", "function" },
    { "src/cart.js", "return", "keyword" },
    { "src/index.js", '"pencil"', "string" },
  },
  go = {
    { "store/store.go", "func", "keyword" },
    { "store/store.go", "OpenDefault() Store", "function" },
    { "store/store.go", '"key not found"', "string" },
    { "store/store.go", "error)", "type" },
    { "go.mod", "module", "keyword" },
  },
  rust = {
    { "src/store.rs", "trait", "keyword" },
    { "src/store.rs", "Store {", "type" },
    { "src/store.rs", "open_default", "function" },
    { "src/store.rs", '"greeting"', "string" },
    { "Cargo.toml", '"store"', "string" },
  },
  sql = {
    { "report.sql", "SELECT", "keyword" },
    { "report.sql", "SUM", "function" },
    { "report.sql", "10", "number" },
    { "schema.sql", "CREATE", "keyword" },
    { "schema.sql", "INTEGER", "type" },
  },
  python = {
    { "inventory/stock.py", "class Warehouse", "keyword" },
    { "inventory/stock.py", "count_items", "function" },
    { "inventory/stock.py", "int]", "type" },
    { "main.py", '"pencil"', "string" },
  },
  misc = {
    { "config.yaml", '"demo"', "string" },
    { "config.json", "8080", "number" },
    { "run.sh", "if", "keyword" },
    { "notes.md", "# Title", "markup" },
    { "script.lua", "local", "keyword" },
    { "Dockerfile", "FROM", "keyword" },
    { "page.html", "body", "tag" },
    { "style.css", "color", "property" },
    { "Makefile", "build", "function" },
    { "orders.proto", "message", "keyword" },
    { "main.tf", "upper", "function" },
    { "job.hcl", "true", "boolean" },
    { "change.diff", "+port", "diff.plus" },
    { "COMMIT_EDITMSG", "Change", "markup" },
    { "schema.graphql", "type", "keyword" },
  },
}

for _, dir in ipairs({ "typescript", "javascript", "go", "rust", "sql", "python", "misc" }) do
  start(dir)
  for _, case in ipairs(highlighting[dir]) do
    local path, text, capture = unpack(case)
    test(("%s: %s is coloured as %s"):format(path, text, capture), function()
      local target = go_to(dir, path, text)
      local found = wait("highlighting", function()
        local result = lua(
          [[
          if not vim.treesitter.highlighter.active[vim.api.nvim_get_current_buf()] then return false end
          local normal = vim.api.nvim_get_hl(0, { name = "Normal", link = false }).fg
          local names = {}
          for _, item in ipairs(vim.treesitter.get_captures_at_pos(0, ...)) do
            local group = "@" .. item.capture .. "." .. item.lang
            local hl = vim.api.nvim_get_hl(0, { name = group, link = false })
            names[#names + 1] = { item.capture, hl.fg ~= nil and hl.fg ~= normal or hl.bold or false }
          end
          return #names > 0 and names
        ]],
          target.line - 1,
          target.column - 1
        )
        return result
      end, 5000)
      for _, item in ipairs(found) do
        if vim.startswith(item[1], capture) and item[2] then
          return "@" .. item[1]
        end
      end
      error("captures: " .. vim.inspect(found), 0)
    end)
  end
  test(dir .. ": no errors or messages", function()
    local messages = stop()
    assert(messages == "", messages)
  end)
end

-- use: a call site, from which everything is reached. others: every further place it is used.
local projects = {
  {
    dir = "typescript",
    server = "ts_ls",
    file_query = "regis",
    use = { "src/registry.ts", "describeShape(shape)" },
    definition = { "src/shapes.ts", "function describeShape" },
    others = {
      { "src/registry.ts", "describeShape" },
      { "src/index.ts", "describeShape" },
      { "src/index.ts", "describeShape(new" },
    },
    word = "describeShape",
    grep = { "shape.area()", { "src/shapes.ts", "shape.area()" } },
    symbols = { "Circle", "Square", "describeShape" },
    pick = { "Square", { "src/shapes.ts", "class Square" } },
    project_symbol = { "ShapeRegistry", "src/shapes.ts", { "src/registry.ts", "class ShapeRegistry" } },
    implementations = {
      { "src/shapes.ts", "area(): number;" },
      { { "src/shapes.ts", "area(): number {" }, { "src/shapes.ts", "area(): number {", 2 } },
    },
    type_definition = { { "src/registry.ts", "shape)" }, { "src/shapes.ts", "interface Shape" } },
    hover = "describeShape(shape: Shape): string",
  },
  {
    dir = "javascript",
    server = "ts_ls",
    file_query = "check",
    use = { "src/checkout.js", "computeTotal(cart)" },
    definition = { "src/cart.js", "function computeTotal" },
    others = {
      { "src/checkout.js", "computeTotal" },
      { "src/index.js", "computeTotal" },
      { "src/index.js", "computeTotal(cart)" },
    },
    word = "computeTotal",
    grep = { "paid: total", { "src/checkout.js", "paid: total" } },
    symbols = { "Cart", "computeTotal" },
    pick = { "computeTotal", { "src/cart.js", "function computeTotal" } },
    project_symbol = { "checkout", "src/cart.js", { "src/checkout.js", "function checkout" } },
    hover = "computeTotal(cart",
  },
  {
    dir = "go",
    server = "gopls",
    file_query = "memory",
    use = { "store/memory.go", "ErrNotFound" },
    definition = { "store/store.go", "var ErrNotFound" },
    others = { { "store/file.go", "ErrNotFound" } },
    word = "ErrNotFound",
    grep = { "greeting", { "main.go", 'Lookup("greeting")' } },
    symbols = { "ErrNotFound", "Store", "OpenDefault" },
    pick = { "OpenDefault", { "store/store.go", "func OpenDefault" } },
    project_symbol = { "FileStore", "main.go", { "store/file.go", "type FileStore" } },
    implementations = {
      { "store/store.go", "Store interface" },
      { { "store/memory.go", "type MemoryStore" }, { "store/file.go", "type FileStore" } },
    },
    type_definition = { { "main.go", "s.Lookup" }, { "store/store.go", "type Store" } },
    hover = "ErrNotFound is returned when a key has no value",
  },
  {
    dir = "rust",
    server = "rust_analyzer",
    file_query = "main",
    use = { "src/main.rs", "open_default()" },
    definition = { "src/store.rs", "pub fn open_default" },
    others = { { "src/main.rs", "open_default" } },
    word = "open_default",
    grep = { "no greeting", { "src/main.rs", "no greeting" } },
    symbols = { "Store", "lookup", "open_default" },
    pick = { "open_default", { "src/store.rs", "pub fn open_default" } },
    project_symbol = { "FileStore", "src/main.rs", { "src/file.rs", "pub struct FileStore" } },
    implementations = {
      { "src/store.rs", "Store {" },
      { { "src/file.rs", "impl Store" }, { "src/memory.rs", "impl Store" } },
    },
    type_definition = { { "src/main.rs", "store.lookup" }, { "src/store.rs", "pub trait Store" } },
    hover = "The store used when nothing is configured",
  },
  {
    dir = "python",
    server = "pyright",
    file_query = "report",
    use = { "inventory/report.py", "count_items(warehouse)" },
    definition = { "inventory/stock.py", "def count_items" },
    others = {
      { "inventory/report.py", "count_items" },
      { "main.py", "count_items" },
      { "main.py", "count_items(warehouse)" },
    },
    word = "count_items",
    grep = { "items in stock", { "inventory/report.py", "items in stock" } },
    symbols = { "Warehouse", "count_items" },
    pick = { "count_items", { "inventory/stock.py", "def count_items" } },
    project_symbol = { "build_report", "inventory/stock.py", { "inventory/report.py", "def build_report" } },
    type_definition = { { "inventory/report.py", "warehouse)" }, { "inventory/stock.py", "class Warehouse" } },
    hover = "count_items",
  },
}

for _, project in ipairs(projects) do
  local dir = project.dir
  local function place(spec)
    return at(dir, spec[1], spec[2], spec[3])
  end
  local function places(specs)
    return vim.tbl_map(place, specs)
  end
  local function named(suffix)
    return dir .. ": " .. suffix
  end
  local use, definition = place(project.use), place(project.definition)
  local function to_use()
    go_to(dir, project.use[1], project.use[2])
    wait_for_server(project.server)
  end

  start(dir, { use.path })

  -- First thing after opening, while the server is still loading the project.
  test(named("gD right after opening lands on the definition"), function()
    wait_for_server(project.server)
    lua("vim.api.nvim_win_set_cursor(0, { ... })", use.line, use.column - 1)
    keys("gD")
    expect_position(definition)
    return here(position())
  end)

  test(named("<leader>ff finds and opens a file"), function()
    keys("<Space>ff")
    wait("the file picker", function()
      return picker().open
    end)
    keys(project.file_query)
    choose({ path = project.use[1] })
    assert(position().path == project.use[1], "opened " .. position().path)
  end)

  test(named("<leader>fs searches text and opens the match"), function()
    local query, target = project.grep[1], place(project.grep[2])
    keys("<Space>fs")
    wait("the grep picker", function()
      return picker().open
    end)
    keys((query:gsub("%(", "\\("):gsub("%)", "\\)")))
    choose(target)
    expect_position(target)
    return here(position())
  end)

  test(named("<leader>fc searches the word under the cursor"), function()
    to_use()
    keys("<Space>fc")
    choose(definition)
    expect_position(definition)
    return here(position())
  end)

  test(named("gD goes to the definition, <C-o> comes back"), function()
    to_use()
    keys("gD")
    expect_position(definition)
    local landed = here(position())
    keys("<C-o>")
    expect_position(use)
    return landed
  end)

  test(named("gR lists every other use"), function()
    to_use()
    keys("gR")
    wait("the references picker", function()
      return picker().open
    end)
    local wanted = vim.list_extend({ definition }, places(project.others))
    local count = expect_items(wanted)
    choose(wanted[#wanted])
    expect_position(wanted[#wanted])
    keys("<C-o>")
    expect_position(use)
    return count
  end)

  test(named("gd and ghd open the definition in a split"), function()
    for _, lhs in ipairs({ "gd", "ghd" }) do
      to_use()
      keys(lhs)
      expect_position(definition)
      assert(windows() == 2, lhs .. " left " .. windows() .. " windows")
      keys("<Space>sx")
      wait("the split to close", function()
        return windows() == 1
      end)
      expect_position(use)
    end
  end)

  test(named("<leader>fo lists the symbols of the file"), function()
    go_to(dir, project.definition[1], project.definition[2])
    wait_for_server(project.server)
    keys("<Space>fo")
    wait("every symbol", function()
      local names = vim.tbl_map(function(item)
        return item.symbol or ""
      end, picker().items or {})
      for _, symbol in ipairs(project.symbols) do
        if not vim.tbl_contains(names, symbol) then
          return false
        end
      end
      return true
    end)
    local symbol, target = project.pick[1], place(project.pick[2])
    keys(symbol)
    choose(target)
    expect_position(target)
    return here(position())
  end)

  test(named("<leader>fm lists functions and classes"), function()
    go_to(dir, project.definition[1], project.definition[2])
    wait_for_server(project.server)
    keys("<Space>fm")
    wait("functions and classes", function()
      return #(picker().items or {}) > 0
    end)
    close_picker()
  end)

  test(named("<leader>fS finds a symbol defined in another file"), function()
    local symbol, from, target = project.project_symbol[1], project.project_symbol[2], place(project.project_symbol[3])
    lua("vim.cmd.edit(...)", from)
    wait_for_server(project.server)
    keys("<Space>fS")
    wait("the symbol picker", function()
      return picker().open
    end)
    keys(symbol)
    wait("the full symbol name on screen", function()
      return screen():find(vim.fs.basename(target.path) .. "%s+" .. symbol .. "%s")
    end)
    choose(target)
    expect_position(target)
    return here(position())
  end)

  if project.implementations then
    test(named("gi lists the implementations"), function()
      local from, wanted = project.implementations[1], places(project.implementations[2])
      go_to(dir, from[1], from[2])
      wait_for_server(project.server)
      keys("gi")
      wait("the implementations picker", function()
        return picker().open
      end)
      local count = expect_items(wanted)
      choose(wanted[2])
      expect_position(wanted[2])
      return count
    end)
  end

  if project.type_definition then
    test(named("gt goes to the type"), function()
      local from, target = project.type_definition[1], place(project.type_definition[2])
      go_to(dir, from[1], from[2])
      wait_for_server(project.server)
      keys("gt")
      expect_position(target)
      return here(position())
    end)
  end

  test(named("K shows documentation"), function()
    to_use()
    keys("K")
    wait("the hover window", function()
      return screen():find(project.hover, 1, true)
    end)
    keys("<Esc>jk")
  end)

  test(named("no errors or messages"), function()
    local messages = stop()
    assert(messages == "", messages)
  end)
end

start("misc")
test("a long message does not stop at a prompt", function()
  lua("vim.notify(('long '):rep(100) .. '\\nsecond line', vim.log.levels.ERROR)")
  keys("ix<Esc>")
  wait("the typed letter", function()
    return lua("return vim.api.nvim_get_current_line()") == "x"
  end)
  assert(stop():find("second line", 1, true), "the full text is not in :messages")
end)

start("rust", { "src/store.rs" })
test("rust: the standard library can be read like the project", function()
  wait_for_server("rust_analyzer")
  go_to("rust", "src/main.rs", "String::from")
  wait_for_server("rust_analyzer")
  keys("gD")
  wait("the source of String", function()
    return position().path:find("/library/alloc/src/string.rs", 1, true)
  end)
  wait_for_server("rust_analyzer")
  keys("K")
  wait("the hover window", function()
    return screen():find("pub struct String", 1, true)
  end)
  local messages = stop()
  assert(messages == "", messages)
end)

-- Rust comes from the machine, so all or a part of it can be missing.
local fallback = vim.fs.normalize(arg[1] .. "/../../share/nvim-portable/tools/fallback")
local real = vim.fn.exepath("rustc")

test("rust: without cargo one message says so", function()
  assert(vim.uv.fs_rename(fallback, fallback .. "-away"))
  start("rust", { "src/main.rs" }, { PATH = "/usr/bin:/bin" })
  assert(vim.uv.fs_rename(fallback .. "-away", fallback))
  lua("vim.cmd.edit('src/store.rs')")
  wait("highlighting", function()
    return lua("return vim.treesitter.highlighter.active[vim.api.nvim_get_current_buf()] ~= nil")
  end)
  local messages = stop()
  assert(messages == "Rust navigation is off: the 'cargo' command is not in PATH", messages)
end)

test("rust: without rust-src one message says so, the project still works", function()
  local dir = vim.fn.tempname()
  vim.fn.mkdir(dir, "p")
  vim.fn.writefile({
    "#!/bin/sh",
    '[ "$*" = "--print sysroot" ] && exec echo ' .. dir,
    "exec " .. real .. ' "$@"',
  }, dir .. "/rustc")
  vim.uv.fs_chmod(dir .. "/rustc", 493)
  start("rust", { "src/main.rs" }, { PATH = dir .. ":" .. vim.env.PATH })
  -- Not something inside println!, which is itself a part of the standard library.
  go_to("rust", "src/main.rs", "lookup")
  wait_for_server("rust_analyzer")
  keys("gD")
  expect_position(at("rust", "src/store.rs", "fn lookup"))
  local messages = stop()
  assert(messages:find("^[^\n]*Run 'rustup component add rust%-src'$"), messages)
end)

-- Everything that does not depend on the language.
start("typescript", { "src/index.ts" })

test("<leader>fr lists files from earlier sessions", function()
  keys("<Space>fr")
  wait("the recent files", function()
    return picker().ready
  end)
  keys(vim.fs.basename(fixtures) .. "/typescript/src/shapes")
  choose({ path = "src/shapes.ts" })
end)

test("<C-q> sends all results to the Trouble list", function()
  keys("<Space>fs")
  wait("the grep picker", function()
    return picker().open
  end)
  keys("describeShape")
  wait("results", function()
    return #(picker().items or {}) == 5
  end)
  keys("<C-q>")
  wait("the Trouble window", function()
    return lua([[
      for _, w in ipairs(vim.api.nvim_list_wins()) do
        if vim.bo[vim.api.nvim_win_get_buf(w)].filetype == "trouble" then return true end
      end
      return false
    ]])
  end)
  assert(lua("return #vim.fn.getqflist()") == 5, "quickfix list has " .. lua("return #vim.fn.getqflist()"))
  keys("<Space>xQ")
  wait("Trouble to close", function()
    return windows() == 1
  end)
end)

test("an empty Trouble list does not stop at a prompt", function()
  keys("<Space>xx")
  wait("Trouble", function()
    return windows() == 2
  end)
  keys("<Space>xx")
  wait("Trouble to close", function()
    return windows() == 1
  end)
end)

test("<C-j> and <C-k> move the selection", function()
  keys("<Space>ff")
  wait("files", function()
    return #(picker().items or {}) > 2 and picker().selected
  end)
  local first = picker().selected.path
  keys("<C-k>")
  wait("the selection to move", function()
    return picker().selected.path ~= first
  end)
  keys("<C-j>")
  wait("the selection to move back", function()
    return picker().selected.path == first
  end)
  close_picker()
end)

test("split keys: <leader>sv sh sm se sx and <C-h/l>", function()
  keys("<Space>sv")
  wait("two windows", function()
    return windows() == 2
  end)
  local right = lua("return vim.api.nvim_get_current_win()")
  keys("<C-h>")
  wait("the left window", function()
    return lua("return vim.api.nvim_get_current_win()") ~= right
  end)
  keys("<C-l>")
  wait("the right window", function()
    return lua("return vim.api.nvim_get_current_win()") == right
  end)
  keys("<Space>sm")
  wait("a maximized split", function()
    return lua("return vim.api.nvim_win_get_width(0)") > 100
  end)
  keys("<Space>sm")
  wait("equal splits", function()
    return lua("return vim.api.nvim_win_get_width(0)") < 100
  end)
  keys("<Space>sh")
  wait("three windows", function()
    return windows() == 3
  end)
  keys("<Space>sx")
  wait("two windows", function()
    return windows() == 2
  end)
  keys("<Space>sx")
  wait("one window", function()
    return windows() == 1
  end)
end)

test("<leader>ee opens the tree, <CR> opens a file", function()
  keys("<Space>ee")
  wait("the tree", function()
    return lua("return vim.bo.filetype") == "NvimTree" and screen():find("tsconfig.json", 1, true)
  end)
  keys("/package.json<CR><CR>")
  wait("package.json", function()
    return position().path == "package.json"
  end)
  keys("<Space>ee")
  wait("the tree to close", function()
    return windows() == 1
  end)
end)

test("]d and [d move between problems", function()
  lua("vim.cmd.edit('src/index.ts')")
  wait_for_server("ts_ls")
  keys("ggOconst broken: number = 'text';<Esc>")
  wait("a diagnostic", function()
    -- The server may report a hint about the same line first.
    return lua("return #vim.diagnostic.get(0, { severity = vim.diagnostic.severity.ERROR })") > 0
  end)
  keys("G]d")
  wait("the cursor on the problem", function()
    return position().line == 1
  end)
  wait("the message", function()
    return screen():find("not assignable", 1, true)
  end)
  keys("G[d")
  wait("the cursor on the problem", function()
    return position().line == 1
  end)
  keys("<Space>xx")
  wait("the Trouble list", function()
    return windows() == 2 and screen():find("not assignable", 1, true)
  end)
  keys("<Space>xx")
  wait("Trouble to close", function()
    return windows() == 1
  end)
  lua("vim.cmd('edit!')")
end)

test("<leader>rn renames across files", function()
  go_to("typescript", "src/shapes.ts", "describeShape")
  wait_for_server("ts_ls")
  keys("<Space>rn")
  wait("the rename prompt", function()
    return screen():find("New Name", 1, true)
  end)
  keys("<C-u>explainShape<CR>")
  wait("the new name in other files", function()
    return lua([[
      for _, path in ipairs({ "src/index.ts", "src/registry.ts" }) do
        local buf = vim.fn.bufnr(path)
        if buf < 0 or not vim.api.nvim_buf_is_loaded(buf) then return false end
        if not table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false)):find("explainShape") then return false end
      end
      return true
    ]])
  end)
  lua("vim.cmd('silent! bufdo edit!')")
end)

test("completion offers a member from another file", function()
  go_to("typescript", "src/index.ts", "registry.report")
  wait_for_server("ts_ls")
  keys("O")
  wait("insert mode", function()
    return lua("return vim.api.nvim_get_mode().mode") == "i"
  end)
  type_slowly("registry.")
  wait("the completion menu", function()
    return screen():find("register", 1, true) and screen():find("Method", 1, true)
  end)
  keys("<Esc>")
  lua("vim.cmd('edit!')")
end)

test("]m, vam, gcc and ysiw work", function()
  lua("vim.cmd.edit('src/shapes.ts')")
  keys("gg]m")
  expect_position(at("typescript", "src/shapes.ts", "constructor"))
  keys("vam<Esc>")
  expect_position(at("typescript", "src/shapes.ts", "constructor"))
  keys("gcc")
  wait("a comment", function()
    return vim.startswith(vim.trim(lua("return vim.api.nvim_get_current_line()")), "//")
  end)
  keys('u0wysiw"')
  wait("quotes", function()
    return lua("return vim.api.nvim_get_current_line()"):find('"constructor"', 1, true)
  end)
  lua("vim.cmd('edit!')")
end)

test("which-key shows the leader menu", function()
  keys("<Space>")
  wait("the menu", function()
    return screen():find("explorer", 1, true) and screen():find("splits", 1, true)
  end)
  keys("<Esc>")
end)

test("git signs mark a changed line", function()
  vim.system({ "git", "init", "-q" }, { cwd = directory() }):wait()
  vim.system({ "git", "add", "." }, { cwd = directory() }):wait()
  vim
    .system({ "git", "-c", "user.name=t", "-c", "user.email=t@example.com", "commit", "-qm", "t" }, { cwd = directory() })
    :wait()
  lua("vim.cmd.edit('src/registry.ts')")
  keys("Gocdef<Esc>:noautocmd write<CR>")
  lua("vim.cmd('edit!')")
  wait("the added line to be noticed", function()
    return lua("return (vim.b.gitsigns_status_dict or {}).added == 1")
  end)
  keys("gg]h")
  wait("the changed line", function()
    return lua("return vim.api.nvim_get_current_line()") == "cdef"
  end)
  keys("dd:noautocmd write<CR>")
  vim.fn.delete(directory() .. "/.git", "rf")
end)

test("no errors or messages", function()
  -- Saving and undoing report what they did; anything else is unexpected.
  local messages = stop():gsub("[^\n]*written\n?", ""):gsub("[^\n]*seconds? ago\n?", "")
  assert(vim.trim(messages) == "", messages)
end)

driver.finish()
