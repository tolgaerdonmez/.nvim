-- Run by `./install.sh check` inside the real config, against a copy of tests/fixtures.
local fixtures = vim.uv.fs_realpath(vim.env.NVIM_PORTABLE_CHECK)
local nvim_version, rg_version, node_version, gopls_version, delve_version =
  unpack(vim.split(vim.env.NVIM_PORTABLE_VERSIONS, " ", { plain = true }))
local data, config = vim.fn.stdpath("data"), vim.fn.stdpath("config")
local failures = 0

local function report(status, name, detail)
  io.stdout:write(("%-4s  %s%s\n"):format(status, name, detail and (": " .. detail) or ""))
end

-- A check passes unless it raises; the string it returns is shown next to its name.
local function check(name, fn)
  local ok, detail = pcall(fn)
  if not ok then
    failures = failures + 1
  end
  report(ok and "PASS" or "FAIL", name, detail and tostring(detail) or nil)
end

local function run(...)
  local result = vim.system({ ... }, { text = true }):wait(30000)
  assert(result.code == 0, table.concat({ ... }, " ") .. " failed")
  return vim.trim(result.stdout)
end

local function expect(actual, wanted)
  assert(actual == wanted, ("expected %s, found %s"):format(wanted, actual))
  return actual
end

local function read_json(path)
  return vim.json.decode(table.concat(vim.fn.readfile(path), "\n"))
end

check("Neovim", function()
  local v = vim.version()
  return expect(("%d.%d.%d"):format(v.major, v.minor, v.patch), nvim_version)
end)

check("ripgrep", function()
  assert(vim.startswith(vim.fn.exepath("rg"), data), "the pinned copy is not first in PATH")
  return expect(run("rg", "--version"):match("ripgrep (%S+)"), rg_version)
end)

check("Node for the language servers", function()
  return expect(run(require("portable.paths").node, "--version"), "v" .. node_version)
end)

check("Plugins at their locked commits", function()
  local lock = read_json(config .. "/lazy-lock.json")
  for name, entry in pairs(lock) do
    local dir = data .. "/lazy/" .. name
    assert(vim.uv.fs_stat(dir), name .. " is missing")
    expect(name .. " " .. run("git", "-C", dir, "rev-parse", "HEAD"), name .. " " .. entry.commit)
  end
  return vim.tbl_count(lock) .. " plugins"
end)

check("Plugins load", function()
  require("lazy").load({ plugins = vim.tbl_keys(require("lazy.core.config").plugins) })
  expect(vim.trim(vim.fn.execute("messages")), "")
end)

check("Fuzzy matcher (fzf-native)", function()
  require("telescope").extensions.fzf.native_fzf_sorter()
end)

check("Colour scheme", function()
  return vim.g.colors_name
end)

check("Clipboard", function()
  return assert(
    vim.fn["provider#clipboard#Executable"]() ~= "" and vim.fn["provider#clipboard#Executable"](),
    "none found, so y and p stay inside Neovim"
  )
end)

local function open(path)
  vim.cmd.edit(vim.fn.fnameescape(fixtures .. "/" .. path))
  return vim.api.nvim_get_current_buf()
end

-- Counts treesitter captures that really colour something in the buffer.
local function captures(bufnr)
  local parser = assert(vim.treesitter.get_parser(bufnr))
  assert(vim.treesitter.highlighter.active[bufnr], "highlighting is not active")
  local query = assert(vim.treesitter.query.get(parser:lang(), "highlights"), "no highlight query")
  local count = 0
  for _ in query:iter_captures(parser:parse()[1]:root(), bufnr) do
    count = count + 1
  end
  assert(count > 0, "no captures")
  return parser:lang(), count
end

for _, path in ipairs({
  "typescript/src/shapes.ts",
  "typescript/src/Badge.tsx",
  "javascript/src/cart.js",
  "go/store/store.go",
  "go/go.mod",
  "rust/src/store.rs",
  "rust/Cargo.toml",
  "misc/go.sum",
  "sql/report.sql",
  "python/inventory/stock.py",
  "misc/config.json",
  "misc/config.yaml",
  "misc/run.sh",
  "misc/notes.md",
  "misc/script.lua",
  "misc/Dockerfile",
  "misc/page.html",
  "misc/style.css",
  "misc/Makefile",
  "misc/orders.proto",
  "misc/main.tf",
  "misc/job.hcl",
  "misc/change.diff",
  "misc/COMMIT_EDITMSG",
  "misc/schema.graphql",
}) do
  check("Highlighting " .. path, function()
    return ("%s, %d captures"):format(captures(open(path)))
  end)
end

-- Opens a file, then asks its server for the definition of a symbol that lives in another file
-- and for the same symbol by name across the project.
local function navigation(label, server, path, symbol, target, version)
  check(label, function()
    local bufnr = open(path)
    local started = vim.uv.hrtime()
    local client
    assert(
      vim.wait(30000, function()
        client = vim.lsp.get_clients({ bufnr = bufnr, name = server })[1]
        return client and client.initialized
      end, 50),
      server .. " did not start"
    )
    vim.api.nvim_win_set_cursor(0, { 1, 0 })
    assert(vim.fn.search("\\<" .. symbol .. "\\>(", "W") > 0, "symbol not in fixture")

    local function ask(method, params)
      local found
      vim.wait(60000, function()
        local response = client:request_sync(method, params, 10000, bufnr)
        local result = response and response.result or {}
        for _, item in ipairs(vim.islist(result) and result or { result }) do
          local location = item.location or item
          local uri = location.uri or location.targetUri
          if uri and vim.endswith(uri, target) then
            found = true
          end
        end
        return found
      end, 250)
      assert(found, method .. " did not find " .. symbol .. " in " .. target)
    end
    ask("textDocument/definition", vim.lsp.util.make_position_params(0, client.offset_encoding))
    ask("workspace/symbol", { query = symbol })
    return ("%s %s, answered after %.1f s"):format(server, version(), (vim.uv.hrtime() - started) / 1e9)
  end)
end

local wanted = read_json(config .. "/servers/package.json").dependencies
local function npm_version(package)
  return function()
    local installed = read_json(require("portable.paths").servers .. "/" .. package .. "/package.json").version
    return expect(installed, wanted[package])
  end
end

local tools = require("portable.paths").tools
local function pinned(name)
  return function()
    return vim.fs.basename(assert(vim.uv.fs_realpath(tools .. "/" .. name), name .. " is missing"))
  end
end

local ts = npm_version("typescript-language-server")
navigation("Navigation TypeScript", "ts_ls", "typescript/src/registry.ts", "describeShape", "src/shapes.ts", ts)
navigation("Navigation JavaScript", "ts_ls", "javascript/src/checkout.js", "computeTotal", "src/cart.js", ts)
navigation("Navigation Python", "pyright", "python/main.py", "count_items", "stock.py", npm_version("pyright"))
if vim.uv.fs_stat(data .. "/without-go") then
  report("SKIP", "Navigation Go", "installed with --without-go")
else
  navigation("Navigation Go", "gopls", "go/main.go", "OpenDefault", "store/store.go", function()
    return expect(run(require("portable.paths").gopls, "version"):match("gopls v(%S+)"), gopls_version)
  end)
end

-- Why Rust cannot be tested here, if it cannot.
local no_rust = vim.uv.fs_stat(data .. "/without-rust") and "installed with --without-rust"
for _, tool in ipairs({ "cargo", "rustc" }) do
  if not no_rust and vim.fn.executable(tool) == 0 then
    no_rust = ("needs '%s' in PATH (https://rustup.rs)"):format(tool)
  end
end
if no_rust then
  report("SKIP", "Navigation Rust", no_rust)
else
  navigation("Navigation Rust", "rust_analyzer", "rust/src/main.rs", "open_default", "src/store.rs", function()
    return (pinned("rust-analyzer")():gsub("^rust%-analyzer%-", ""))
  end)
  local library = vim.env.RUST_SRC_PATH or run("rustc", "--print", "sysroot") .. "/lib/rustlib/src/rust/library"
  if not vim.uv.fs_stat(library) then
    report("SKIP", "Navigation Rust standard library", "needs its sources ('rustup component add rust-src' gets them)")
  end
end

-- Starts a program under the debugger, stops at a line, and lets it go again.
local function debugging(label, path, text, adapter)
  check("Debugging " .. label, function()
    local detail = adapter()
    open(path)
    vim.api.nvim_win_set_cursor(0, { 1, 0 })
    local line = vim.fn.search(text, "W")
    assert(line > 0, "line not in fixture")
    local dap, debug = require("dap"), require("portable.debug")
    dap.clear_breakpoints()
    dap.set_breakpoint()
    debug.file()
    local stopped, started
    vim.wait(90000, function()
      local session = dap.session()
      started = started or session ~= nil
      stopped = session and session.stopped_thread_id and session.current_frame
      return stopped or started and not session
    end, 50)
    local at = stopped and stopped.line
    -- An adapter that is stopped in the middle of reporting complains about it.
    vim.wait(500)
    debug.stop()
    vim.wait(5000, function()
      return next(dap.sessions()) == nil
    end, 50)
    assert(at, "the program did not stop at the breakpoint")
    expect(at, line)
    return detail
  end)
end

-- nvim-dap announces every start and end.
vim.notify = function() end

debugging("TypeScript", "typescript/src/index.ts", "registry.register", pinned("js-debug"))
debugging("JavaScript", "javascript/src/index.js", "cart.add", pinned("js-debug"))

-- The sample needs a .venv, like any uv project.
local venv = fixtures .. "/python/.venv"
for _, cmd in ipairs({
  { "uv", "venv", "--offline", "--python", ">=3.10", venv },
  { "python3", "-m", "venv", "--without-pip", venv },
}) do
  if vim.fn.executable(cmd[1]) == 1 and vim.fn.executable(venv .. "/bin/python") == 0 then
    vim.system(cmd):wait(30000)
  end
end
local python_version = vim.fn.executable(venv .. "/bin/python") == 1
    and vim
      .system({ venv .. "/bin/python", "-c", "import sys; print(sys.version_info[0] * 100 + sys.version_info[1])" })
      :wait().stdout
  or ""
if (tonumber(vim.trim(python_version)) or 0) >= 310 then
  debugging("Python", "python/main.py", "warehouse.restock", pinned("debugpy"))
else
  report("SKIP", "Debugging Python", "needs Python 3.10 or newer ('uv python install' gets one)")
end

if vim.uv.fs_stat(data .. "/without-go") then
  report("SKIP", "Debugging Go", "installed with --without-go")
else
  io.stdout:write("      (Go: if macOS asks for a password now, that is Delve asking to control the sample program)\n")
  debugging("Go", "go/main.go", "fmt.Println", function()
    return "delve " .. expect(run(require("portable.paths").delve, "version"):match("Version: (%S+)"), delve_version)
  end)
end

if no_rust then
  report("SKIP", "Debugging Rust", no_rust)
else
  debugging("Rust", "rust/src/main.rs", "println!", pinned("codelldb"))
end

for _, client in ipairs(vim.lsp.get_clients()) do
  client:stop(true)
end
io.stdout:write(failures == 0 and "\nEverything passed.\n" or ("\n%d failed.\n"):format(failures))
vim.cmd(failures == 0 and "qall!" or "cquit 1")
