-- One set of debugger actions for Python, Go, Rust, JavaScript and TypeScript.
local paths = require("portable.paths")

local M = {}

local SKIP = { "<node_internals>/**", "**/node_modules/**" }
local WARN = vim.log.levels.WARN

-- Raised for problems the user can fix; shown as a plain message.
local function stop_with(message)
  error({ message = message }, 0)
end

local function current_file()
  local path = vim.api.nvim_buf_get_name(0)
  if path == "" or vim.bo.buftype ~= "" then
    stop_with("Open a source file first")
  end
  return vim.fs.normalize(path)
end

local function project_root(path, markers)
  return vim.fs.root(path, markers) or vim.fs.root(path, ".git") or vim.fs.dirname(path)
end

-- The innermost syntax node around the cursor for which fn returns something, going outwards.
local function climb(fn)
  local parser = vim.treesitter.get_parser(0, nil, { error = false })
  if not parser then
    return
  end
  -- On its own Neovim only parses what is on screen.
  parser:parse()
  local node = vim.treesitter.get_node()
  while node do
    fn(node)
    node = node:parent()
  end
end

local function text(node)
  return vim.treesitter.get_node_text(node, 0)
end

local function field(node, name)
  return node:field(name)[1]
end

-- A compiled program can have any name, so only the many that belong to the system and to apps go.
local function maybe_compiled(command)
  return not command:match("^/System/") and not command:match("^/usr/") and not command:find(".app/Contents/", 1, true)
end

-- --- Python ------------------------------------------------------------------

local python = {}

local function python_base(path)
  local root = project_root(path, { "pyproject.toml", "uv.lock", "setup.py", "setup.cfg", "requirements.txt" })
  local interpreter = require("portable.python").find(vim.fs.dirname(path))
  if not interpreter then
    stop_with(("No .venv found for %s. Run 'uv sync' in %s"):format(vim.fs.basename(path), root))
  end
  local settings = vim.fs.dirname(vim.fs.dirname(interpreter)) .. "/pyvenv.cfg"
  local version = vim.uv.fs_stat(settings)
    and table.concat(vim.fn.readfile(settings), "\n"):match("version[_%w]* = (3%.%d+)")
  if version and tonumber(version:match("%d+$")) < 10 then
    stop_with(("The debugger needs Python 3.10 or newer, but the .venv has %s"):format(version))
  end
  return { type = "python", request = "launch", python = interpreter, cwd = root, console = "internalConsole" }
end

function python.file()
  local path = current_file()
  local config = python_base(path)
  config.name = "Python: " .. vim.fs.basename(path)

  -- A file inside a package is run as a module, because its imports start at the package.
  local dir, parts = vim.fs.dirname(path), { vim.fn.fnamemodify(path, ":t:r") }
  while vim.uv.fs_stat(dir .. "/__init__.py") do
    table.insert(parts, 1, vim.fs.basename(dir))
    dir = vim.fs.dirname(dir)
  end
  if #parts > 1 then
    if parts[#parts] == "__main__" or parts[#parts] == "__init__" then
      parts[#parts] = nil
    end
    config.module = table.concat(parts, ".")
    config.env = { PYTHONPATH = dir .. (vim.env.PYTHONPATH and ":" .. vim.env.PYTHONPATH or "") }
  else
    config.program = path
  end
  return config
end

function python.test()
  local path = current_file()
  local names = {}
  climb(function(node)
    local kind = node:type()
    if kind == "function_definition" then
      -- Only the outermost function is a test; helpers inside it are not.
      if names[1] and names[1].kind == kind then
        table.remove(names, 1)
      end
      table.insert(names, 1, { kind = kind, name = text(field(node, "name")) })
    elseif kind == "class_definition" then
      table.insert(names, 1, { kind = kind, name = text(field(node, "name")) })
    end
  end)
  local last = names[#names]
  if not last or not (last.name:match("^test") or last.name:match("^Test")) then
    stop_with("The cursor is not in a test")
  end
  local config = python_base(path)
  if vim.fn.executable(vim.fs.dirname(config.python) .. "/pytest") == 0 then
    stop_with(("pytest is not in %s. Run 'uv add --dev pytest'"):format(config.python:gsub("/bin/python$", "")))
  end
  local id = path
  for _, item in ipairs(names) do
    id = id .. "::" .. item.name
  end
  config.name = "pytest: " .. last.name
  config.module = "pytest"
  config.args = { "-s", id }
  return config
end

function python.attach()
  return {
    {
      label = "Port (python -m debugpy --listen 5678 app.py)",
      port = 5678,
      config = function(port)
        return {
          name = "Python: port " .. port,
          type = "python",
          request = "attach",
          connect = { host = "127.0.0.1", port = port },
          cwd = vim.fn.getcwd(),
        }
      end,
    },
  }
end

-- --- Go ----------------------------------------------------------------------

local go = {}

function go.file()
  local path = current_file()
  local package
  for _, line in ipairs(vim.api.nvim_buf_get_lines(0, 0, -1, false)) do
    package = line:match("^package%s+([%w_]+)")
    if package then
      break
    end
  end
  if package ~= "main" or path:match("_test%.go$") then
    stop_with("This file is not in package main. Open the main file, or debug a test with <leader>dpr")
  end
  return {
    name = "Go: " .. vim.fs.basename(vim.fs.dirname(path)),
    type = "go",
    request = "launch",
    mode = "debug",
    program = vim.fs.dirname(path),
    cwd = project_root(path, { "go.mod" }),
    -- Delve builds from here, which has to be inside the module.
    dlvCwd = vim.fs.dirname(path),
    outputMode = "remote",
  }
end

function go.test()
  local path = current_file()
  if not path:match("_test%.go$") then
    stop_with("The cursor is not in a test")
  end
  -- nvim-dap-go finds the test, including subtests. It only knows the package relative to the
  -- current directory, so the directory is given in full.
  local dir = vim.fs.dirname(path)
  require("dap-go").debug_test({ program = dir, cwd = dir, dlvCwd = dir })
end

function go.attach()
  return {
    {
      label = "Process",
      process = maybe_compiled,
      config = function(pid)
        return { name = "Go: process " .. pid, type = "go", request = "attach", mode = "local", processId = pid }
      end,
    },
    {
      label = "Port (dlv --headless --accept-multiclient --listen 127.0.0.1:2345)",
      port = 2345,
      config = function(port)
        return { name = "Go: port " .. port, type = "go", request = "attach", mode = "remote", port = port }
      end,
    },
  }
end

-- --- Rust --------------------------------------------------------------------

local rust = {}

-- Waits for an answer without blocking the editor. nvim-dap prepares a configuration in a coroutine.
local function await(ask)
  local caller = coroutine.running()
  ask(vim.schedule_wrap(function(...)
    assert(coroutine.resume(caller, ...))
  end))
  return coroutine.yield()
end

local function pick(items, prompt)
  if #items < 2 then
    return items[1]
  end
  return await(function(answer)
    vim.ui.select(items, {
      prompt = prompt,
      format_item = function(item)
        return item.name
      end,
    }, answer)
  end)
end

local function cargo_metadata(path)
  if vim.fn.executable("cargo") == 0 then
    stop_with("Rust debugging is off: the 'cargo' command is not in PATH")
  end
  local root = vim.fs.root(path, "Cargo.toml")
  if not root then
    stop_with("No Cargo.toml found for " .. vim.fs.basename(path))
  end
  local cmd = { "cargo", "metadata", "--no-deps", "--format-version=1" }
  local result = vim.system(cmd, { cwd = root, text = true }):wait()
  if result.code ~= 0 then
    stop_with(vim.trim(result.stderr))
  end
  return vim.json.decode(result.stdout, { luanil = { object = true } })
end

-- The part of a project that a file is compiled into: its library, a binary, an example or a test.
local function cargo_target(metadata, path)
  local found, depth = {}, -1
  for _, package in ipairs(metadata.packages) do
    for _, target in ipairs(package.targets) do
      local dir = vim.fs.dirname(target.src_path)
      local inside = vim.fs.relpath(dir, path)
      local item = { package = package, target = target, inside = inside }
      if target.src_path == path then
        return item
      elseif inside and target.kind[1] ~= "custom-build" and #dir >= depth then
        found, depth = #dir > depth and {} or found, #dir
        table.insert(found, item)
      end
    end
  end
  -- src/ often holds both a library and a binary. The file belongs to the one that declares its module.
  for _, item in ipairs(found) do
    local module = item.inside:match("^[%w_]+")
    local source = table.concat(vim.fn.readfile(item.target.src_path), "\n")
    if source:find("%f[%w]mod%s+" .. module .. "%s*[;{]") then
      return item
    end
  end
  return found[1] or stop_with(vim.fs.basename(path) .. " is not part of this Cargo project")
end

local function cargo_flag(target)
  local kind = target.kind[1]
  if kind == "bin" or kind == "example" or kind == "test" or kind == "bench" then
    return { "--" .. kind, target.name }
  end
  return { "--lib" }
end

local function runnable(packages)
  local result = {}
  for _, package in ipairs(packages) do
    for _, target in ipairs(package.targets) do
      if target.kind[1] == "bin" then
        table.insert(result, { package = package, target = target })
      end
    end
  end
  return result
end

-- The binary this file is the start or a part of, or else those of its package, or of the workspace.
function rust.file()
  local path = vim.uv.fs_realpath(current_file())
  local metadata = cargo_metadata(path)
  local here = cargo_target(metadata, path)
  local kind = here.target.kind[1]
  local choices = (kind == "bin" or kind == "example") and { here } or runnable({ here.package })
  if #choices == 0 then
    choices = runnable(metadata.packages)
  end
  if #choices == 0 then
    stop_with("This project has no binary. Debug a test with <leader>dpr")
  end
  local config = { type = "lldb", request = "launch", cwd = metadata.workspace_root }
  for _, choice in ipairs(choices) do
    choice.name = choice.target.name
    choice.args = { "build", "--manifest-path", choice.package.manifest_path, unpack(cargo_flag(choice.target)) }
    if choice.name == choice.package.default_run then
      choices = { choice }
      break
    end
  end
  if #choices == 1 then
    config.name, config.cargo = "Rust: " .. choices[1].name, { args = choices[1].args }
    return config
  end
  config.name = "Rust: choose a binary"
  -- nvim-dap calls this when it starts. A restart uses the same table, so it does not ask again.
  return setmetatable(config, {
    __call = function()
      local choice = pick(choices, "Binary")
      choices = choice and { choice } or choices
      local cargo = choice and { args = choice.args } or require("dap").ABORT
      return vim.tbl_extend("force", config, { cargo = cargo })
    end,
  })
end

-- #[test], and what other crates call theirs: #[tokio::test], #[rstest], #[test_case(1)].
local function rust_test_attribute(node)
  local previous = node:prev_named_sibling()
  while previous and (previous:type() == "attribute_item" or previous:type():match("comment$")) do
    local name = text(previous):match("^#%[%s*([%w_:]+)")
    if name and name:find("test", 1, true) then
      return name
    end
    previous = previous:prev_named_sibling()
  end
end

function rust.test()
  local path = vim.uv.fs_realpath(current_file())
  local names, attribute = {}, nil
  climb(function(node)
    local kind = node:type()
    while kind == "attribute_item" and node:next_named_sibling() do
      node = node:next_named_sibling()
      kind = node:type()
    end
    if kind == "function_item" and rust_test_attribute(node) then
      names, attribute = { text(field(node, "name")) }, rust_test_attribute(node)
    elseif kind == "mod_item" and attribute then
      table.insert(names, 1, text(field(node, "name")))
    end
  end)
  if not attribute then
    stop_with("The cursor is not in a test")
  end
  local test = names[#names]
  local metadata = cargo_metadata(path)
  local here = cargo_target(metadata, path)
  if here.inside and here.target.src_path ~= path then
    -- src/store/memory.rs and src/store/memory/mod.rs are both the module store::memory.
    local modules = vim.split(here.inside:gsub("%.rs$", ""):gsub("/mod$", ""), "/")
    names = vim.list_extend(modules, names)
  end
  local args = { table.concat(names, "::"), "--nocapture" }
  -- Other macros turn one function into several tests and add to the name.
  if attribute:match("[^:]+$") == "test" then
    table.insert(args, "--exact")
  end
  local dir = vim.fs.dirname(here.package.manifest_path)
  local build = { "test", "--no-run", "--manifest-path", here.package.manifest_path, unpack(cargo_flag(here.target)) }
  return {
    name = "Test: " .. test,
    type = "lldb",
    request = "launch",
    cargo = { args = build },
    args = args,
    -- As `cargo test` does it.
    cwd = dir,
    env = { CARGO_MANIFEST_DIR = dir },
  }
end

function rust.attach()
  return {
    {
      label = "Process",
      process = maybe_compiled,
      config = function(pid)
        local root = project_root(vim.api.nvim_buf_get_name(0), { "Cargo.lock", "Cargo.toml" })
        return { name = "Rust: process " .. pid, type = "lldb", request = "attach", pid = pid, cwd = root }
      end,
    },
  }
end

local build, build_output

local function show_build_output(lines)
  if build_output and vim.api.nvim_buf_is_valid(build_output) then
    vim.api.nvim_buf_delete(build_output, { force = true })
  end
  build_output = nil
  if lines then
    vim.cmd("botright 15new")
    build_output = vim.api.nvim_get_current_buf()
    vim.api.nvim_buf_set_lines(build_output, 0, -1, false, lines)
    vim.bo.buftype, vim.bo.bufhidden, vim.bo.modifiable = "nofile", "wipe", false
    vim.keymap.set("n", "q", "<cmd>close<CR>", { buffer = build_output, desc = "Close" })
  end
end

-- Runs Cargo and returns the programs it built, or nothing after showing why it failed.
local function cargo_build(cargo, cwd)
  local cmd = vim.list_extend({ "cargo" }, cargo.args)
  local separator = vim.iter(ipairs(cmd)):find(function(_, arg)
    return arg == "--"
  end)
  table.insert(cmd, separator or #cmd + 1, "--message-format=json")
  if build then
    vim.notify("Cargo is still building; <leader>dq stops it", WARN)
    return
  end
  vim.api.nvim_echo({ { "Building: cargo " .. table.concat(cargo.args, " ") } }, false, {})
  local result = await(function(answer)
    build = vim.system(cmd, { cwd = cargo.cwd or cwd, env = cargo.env, text = true }, answer)
  end)
  build = nil
  vim.api.nvim_echo({ { "" } }, false, {})
  show_build_output()
  if result.signal ~= 0 then
    return
  end

  local programs, errors = {}, {}
  local filter, testing = cargo.filter or {}, vim.tbl_contains(cargo.args, "test")
  for line in result.stdout:gmatch("[^\n]+") do
    local ok, item = pcall(vim.json.decode, line, { luanil = { object = true } })
    if ok and item.reason == "compiler-message" and item.message.level:match("^error") then
      vim.list_extend(errors, vim.split(vim.trim(item.message.rendered), "\n"))
      table.insert(errors, "")
    elseif
      ok
      and item.executable
      and item.profile.test == testing
      and (not filter.name or filter.name == item.target.name)
      and (not filter.kind or vim.tbl_contains(item.target.kind, filter.kind))
    then
      table.insert(programs, { name = item.target.name, path = item.executable })
    end
  end
  if result.code ~= 0 then
    -- Without an error in the code, the reason is in what Cargo itself says.
    show_build_output(#errors > 0 and errors or vim.split(vim.trim(result.stderr), "\n"))
    vim.notify("The build failed; q closes the errors", WARN)
    return
  elseif #programs == 0 then
    vim.notify("Cargo built no program to debug", WARN)
  end
  return programs
end

-- "cargo" in a configuration says how to build the program, like CodeLLDB has it for VS Code.
local function prepare_rust(config)
  if config.type ~= "lldb" then
    return config
  end
  config = vim.tbl_extend("keep", config, {
    sourceLanguages = { "rust" },
    -- The prompt takes expressions, as in the other languages, and not LLDB commands.
    _adapterSettings = { consoleMode = "evaluate" },
  })
  -- Rust's own summary of a Vec is only its size. Without it, CodeLLDB lists the elements.
  config.preRunCommands = vim.list_extend({
    'type summary delete --category Rust "^(alloc::([a-z_]+::)+)Vec<.+>$"',
    -- CodeLLDB's own list of what to step over, and what every .await goes through.
    "settings set target.process.thread.step-avoid-regexp ^<?(std|core|alloc)::|IntoFuture>::into_future",
  }, config.preRunCommands or {})
  -- Output belongs in the panel, not in a terminal of its own.
  config.terminal, config.console = "console", nil
  if config.cargo and config.cargo ~= require("dap").ABORT then
    local cargo = vim.islist(config.cargo) and { args = config.cargo } or config.cargo
    local programs = cargo_build(cargo, config.cwd)
    local program = programs and pick(programs, "Program")
    config.cargo, config.program = nil, program and program.path or require("dap").ABORT
  end
  return config
end

-- --- JavaScript and TypeScript -----------------------------------------------

local js = {}

-- The project's Node, unless it is missing or too old to load tsx.
local function node_command(root)
  if vim.fn.executable("node") == 1 then
    local result = vim.system({ "node", "--version" }, { cwd = root, text = true }):wait(5000)
    local major, minor = (result.stdout or ""):match("v(%d+)%.(%d+)")
    if major and (tonumber(major) > 20 or (tonumber(major) == 20 and tonumber(minor) >= 6)) then
      return vim.fn.exepath("node")
    end
  end
  return paths.node
end

-- Finds node_modules/<name> for a file, also when a monorepo keeps it further up.
local function node_module(path, name)
  return vim.fs.find(function(entry, dir)
    return entry == "node_modules" and vim.uv.fs_stat(dir .. "/node_modules/" .. name) ~= nil
  end, { path = vim.fs.dirname(path), upward = true, limit = 1 })[1]
end

local function js_base(path)
  local root = project_root(path, { "package.json", "tsconfig.json", "jsconfig.json" })
  return {
    type = "pwa-node",
    request = "launch",
    cwd = root,
    runtimeExecutable = node_command(root),
    console = "internalConsole",
    outputCapture = "std",
    sourceMaps = true,
    -- Otherwise a short program is over before its breakpoints are translated.
    pauseForSourceMap = true,
    resolveSourceMapLocations = { root .. "/**", "!**/node_modules/**" },
    skipFiles = SKIP,
  }
end

local function is_typescript(path)
  return path:match("%.[cm]?tsx?$") ~= nil
end

function js.file()
  local path = current_file()
  local config = js_base(path)
  config.name = "Node: " .. vim.fs.basename(path)
  config.program = path
  if is_typescript(path) then
    local modules = node_module(path, "tsx") or paths.servers
    config.runtimeArgs = { "--import", vim.uri_from_fname(modules .. "/tsx/dist/loader.mjs") }
  end
  return config
end

-- Debugs the JavaScript a TypeScript file was compiled to, stopping in the TypeScript.
function js.compiled()
  local path = current_file()
  local tsconfig = vim.fs.find("tsconfig.json", { path = vim.fs.dirname(path), upward = true, limit = 1 })[1]
  if not is_typescript(path) or not tsconfig then
    return nil
  end
  local ok, parsed = pcall(require("portable.jsonc").read, tsconfig)
  local options = ok and parsed.compilerOptions or {}
  local base, out, source = vim.fs.dirname(tsconfig), options.outDir, options.rootDir
  if not out then
    return nil
  end
  local out_dir = vim.fs.normalize(vim.fs.joinpath(base, out))
  -- Without rootDir, TypeScript strips the directory all sources share, usually src.
  for _, root in ipairs(source and { source } or { "src", "." }) do
    local relative = vim.fs.relpath(vim.fs.normalize(vim.fs.joinpath(base, root)), path)
    if relative then
      local compiled = out_dir .. "/" .. relative:gsub("tsx?$", "js")
      if vim.uv.fs_stat(compiled) then
        local config = js_base(path)
        config.name = "Compiled: " .. (vim.fs.relpath(base, compiled) or compiled)
        config.program = compiled
        config.outFiles = { out_dir .. "/**/*.js", out_dir .. "/**/*.cjs", out_dir .. "/**/*.mjs" }
        return config
      end
    end
  end
end

-- The name of the test around the cursor, as a pattern for vitest and jest. Jest and older vitest
-- join the parts with a space, vitest 5 with " > ".
local function js_test_pattern()
  local names, whole = {}, false
  climb(function(node)
    if node:type() ~= "call_expression" then
      return
    end
    local called = text(field(node, "function")):match("^%w+")
    if called ~= "it" and called ~= "test" and called ~= "describe" and called ~= "suite" then
      return
    end
    local title = field(node, "arguments") and field(node, "arguments"):named_child(0)
    if not title or not (title:type() == "string" or title:type() == "template_string") then
      return
    end
    local name = text(title):sub(2, -2)
    -- Placeholders of it.each and template strings can be anything; the rest is literal.
    name = name:gsub("%${.-}", "\0"):gsub("%%[sdifjoOp#]", "\0"):gsub("%$[%w_.]+", "\0")
    name = name:gsub("[%^%$%.%*%+%?%(%)%[%]{}|\\/]", "\\%0"):gsub("%z", ".*")
    table.insert(names, 1, name)
    whole = whole or called == "it" or called == "test"
  end)
  if #names == 0 then
    stop_with("The cursor is not in a test")
  end
  local separator = "( > | )"
  return "^ ?" .. table.concat(names, separator) .. (whole and "$" or separator), names[#names]
end

function js.test()
  local path = current_file()
  local pattern, name = js_test_pattern()
  local config = js_base(path)
  config.name = "Test: " .. name
  local vitest, jest = node_module(path, "vitest"), node_module(path, "jest")
  if vitest then
    config.program = vitest .. "/vitest/vitest.mjs"
    config.args = { "run", path, "-t", pattern, "--no-file-parallelism", "--testTimeout=0" }
  elseif jest then
    config.program = jest .. "/jest/bin/jest.js"
    config.args = { "--runInBand", "--testTimeout=2147483647", "--runTestsByPath", path, "-t", pattern }
  else
    stop_with("Neither vitest nor jest is installed in this project")
  end
  return config
end

local function listening_ports(pid)
  local ports = {}
  local result = vim.system(
    { "lsof", "-nP", "-a", "-p", tostring(pid), "-iTCP", "-sTCP:LISTEN", "-Fn" },
    { text = true }
  )
  for port in (result:wait().stdout or ""):gmatch(":(%d+)\n") do
    ports[tonumber(port)] = true
  end
  return ports
end

local inspectors = {}

-- A running Node opens its debug port when it receives SIGUSR1. js-debug leaves that to the editor.
-- The port stays open, so the second time it is already there.
local function open_inspector(pid)
  local before, opened = listening_ports(pid), nil
  for _, port in ipairs({ inspectors[pid] or 9229, 9229 }) do
    if before[port] then
      return port
    end
  end
  vim.uv.kill(pid, "sigusr1")
  vim.wait(3000, function()
    for port in pairs(listening_ports(pid)) do
      opened = opened or not before[port] and port
    end
    return opened
  end, 100)
  inspectors[pid] = opened
  return opened
    or stop_with("Process " .. pid .. " did not open a debug port. If it runs with --inspect, attach by port instead")
end

function js.attach()
  local function config(values)
    local root = project_root(vim.api.nvim_buf_get_name(0), { "package.json", "tsconfig.json", "jsconfig.json" })
    return vim.tbl_extend("force", {
      type = "pwa-node",
      request = "attach",
      cwd = root,
      sourceMaps = true,
      resolveSourceMapLocations = { root .. "/**", "!**/node_modules/**" },
      skipFiles = SKIP,
    }, values)
  end
  return {
    {
      label = "Port (node --inspect)",
      port = 9229,
      config = function(port)
        return config({ name = "Node: port " .. port, address = "127.0.0.1", port = port })
      end,
    },
    {
      label = "Process",
      process = function(command)
        local program = vim.fs.basename(command:match("^%S+"))
        return program == "node" or program == "nodejs"
      end,
      config = function(pid)
        return config({ name = "Node: process " .. pid, address = "127.0.0.1", port = open_inspector(pid) })
      end,
    },
  }
end

-- --- shared -------------------------------------------------------------------

local languages = {
  python = python,
  go = go,
  rust = rust,
  javascript = js,
  javascriptreact = js,
  typescript = js,
  typescriptreact = js,
}

local function guarded(fn)
  return function(...)
    local ok, err = pcall(fn, ...)
    if not ok then
      vim.notify(type(err) == "table" and err.message or tostring(err), WARN)
    end
  end
end

local function language()
  local found = languages[vim.bo.filetype]
  if not found then
    stop_with("No debugger for this kind of file")
  end
  return found
end

local function root_session()
  local session = require("dap").session()
  while session and session.parent do
    session = session.parent
  end
  return session
end

local function run(config)
  if config then
    require("dap").run(config)
  end
end

M.file = guarded(function()
  if root_session() then
    return M.restart()
  end
  run(language().file())
end)

M.test = guarded(function()
  if root_session() then
    stop_with("A debug session is already running; stop it with <leader>dq")
  end
  run(language().test())
end)

-- The user's own processes, newest first.
local function processes(accept)
  local ok, result = pcall(function()
    return vim.system({ "ps", "-axo", "pid=,uid=,command=" }, { text = true }):wait()
  end)
  if not ok then
    stop_with("Cannot list the running processes; attach by port instead")
  end
  local list, uid = {}, vim.uv.getuid()
  for line in result.stdout:gmatch("[^\n]+") do
    local pid, owner, command = line:match("^%s*(%d+)%s+(%d+)%s+(.+)$")
    if pid and tonumber(owner) == uid and tonumber(pid) ~= vim.fn.getpid() and accept(command) then
      table.insert(list, 1, { pid = tonumber(pid), command = command })
    end
  end
  return list
end

M.attach = guarded(function()
  if root_session() then
    stop_with("A debug session is already running; stop it with <leader>dq")
  end

  local function ask(choice)
    if not choice then
      return
    end
    if choice.port then
      vim.ui.input({ prompt = "Port: ", default = tostring(choice.port) }, function(answer)
        if answer and tonumber(answer) then
          run(choice.config(tonumber(answer)))
        end
      end)
      return
    end
    local found = processes(choice.process)
    if #found == 0 then
      vim.notify("No running process found", WARN)
      return
    end
    vim.ui.select(
      found,
      {
        prompt = "Attach to process",
        format_item = function(item)
          -- Only the last two parts of every path, or the list is all directories.
          return item.pid .. "  " .. item.command:gsub("%S*/([^/%s]+/[^/%s]+)", "%1")
        end,
      },
      guarded(function(item)
        if item then
          run(choice.config(item.pid))
        end
      end)
    )
  end

  local choices = language().attach()
  if #choices == 1 then
    return ask(choices[1])
  end
  vim.ui.select(choices, {
    prompt = "Attach to",
    format_item = function(item)
      return item.label
    end,
  }, guarded(ask))
end)

local function replace_folder(value, folder)
  if type(value) == "string" then
    return (
      value
        :gsub("%${workspaceFolder}", function()
          return folder
        end)
        :gsub("%${workspaceRoot}", function()
          return folder
        end)
    )
  elseif type(value) == "table" then
    for key, item in pairs(value) do
      value[key] = replace_folder(item, folder)
    end
  end
  return value
end

-- KEY=VALUE lines.
local function read_env_file(path)
  local env = {}
  for _, line in ipairs(vim.fn.readfile(path)) do
    local name, value = line:gsub("^%s*export%s+", ""):match("^%s*([%w_%.]+)%s*=%s*(.-)%s*$")
    if name then
      local quoted = value:match("^'([^']*)'") or value:match('^"([^"]*)"')
      env[name] = quoted or (value:gsub("%s+#.*$", ""))
    end
  end
  return env
end

-- VS Code reads envFile itself and only passes the result on, so the adapters do not know it.
local function add_env_files(config)
  local env = {}
  for _, path in ipairs(type(config.envFile) == "table" and config.envFile or { config.envFile }) do
    if not vim.uv.fs_stat(path) then
      vim.notify("The envFile " .. path .. " does not exist", WARN)
      return vim.tbl_extend("force", config, { envFile = require("dap").ABORT })
    end
    env = vim.tbl_extend("force", env, read_env_file(path))
  end
  return next(env) and vim.tbl_extend("force", config, { env = vim.tbl_extend("force", env, config.env or {}) })
    or config
end

--- Configurations from the nearest .vscode/launch.json, adjusted to the adapters used here.
function M.launch_json()
  local start = vim.bo.buftype == "" and vim.fs.dirname(vim.api.nvim_buf_get_name(0)) or vim.fn.getcwd()
  local file = vim.fs.find(".vscode/launch.json", { path = start, upward = true, limit = 1 })[1]
  if not file then
    return {}
  end
  local folder = vim.fs.dirname(vim.fs.dirname(file))
  local ok, configs = pcall(require("dap.ext.vscode").getconfigs, file)
  if not ok then
    vim.notify("Cannot read " .. file .. ": " .. tostring(configs), WARN)
    return {}
  end
  for _, config in ipairs(configs) do
    local resolved = replace_folder(vim.deepcopy(config), folder)
    for key, value in pairs(resolved) do
      config[key] = value
    end
    if config.type == "go" and config.program then
      -- Delve builds from the package, which may be in a module below the opened folder.
      local is_dir = vim.fn.isdirectory(config.program) == 1
      config.dlvCwd = config.dlvCwd or is_dir and config.program or vim.fs.dirname(config.program)
      config.cwd = config.cwd or config.dlvCwd
    end
    config.cwd = config.cwd or folder
    if config.type == "node" then
      config.type = "pwa-node"
    elseif config.type == "debugpy" or config.type == "python" then
      config.type = "python"
      config.console = "internalConsole"
      if config.request == "launch" and not config.python and not config.pythonPath then
        config.python = require("portable.python").find(config.cwd)
      end
    elseif config.type == "go" then
      config.outputMode = "remote"
      if not config.mode or config.mode == "auto" then
        local is_test = config.request == "launch" and (config.program or ""):match("_test%.go$")
        config.mode = config.request == "attach" and "local" or is_test and "test" or "debug"
      end
    end
    if config.type == "pwa-node" then
      config.console = "internalConsole"
      -- "tsx" and the like are usually only installed in the project.
      local runtime = config.runtimeExecutable
      if runtime and not runtime:find("/", 1, true) then
        local found = vim.fs.find("node_modules/.bin/" .. runtime, { path = config.cwd, upward = true, limit = 1 })
        config.runtimeExecutable = found[1] or runtime
      end
      config.outputCapture = config.outputCapture or "std"
      if config.pauseForSourceMap == nil then
        config.pauseForSourceMap = true
      end
    end
  end
  return configs
end

M.pick_launch_json = guarded(function()
  local configs = M.launch_json()
  if #configs == 0 then
    vim.notify("No .vscode/launch.json found", WARN)
    return
  end
  vim.ui.select(configs, {
    prompt = "launch.json",
    format_item = function(item)
      return item.name
    end,
  }, run)
end)

--- Everything <leader>dc offers when no session is running.
local function configurations()
  local result = {}
  local current = languages[vim.bo.filetype]
  if current then
    for _, kind in ipairs({ "file", "compiled", "test" }) do
      -- The Go test starts itself, so it is only on its own key.
      if current[kind] and not (current == go and kind == "test") then
        local ok, config = pcall(current[kind])
        if ok and config then
          table.insert(result, config)
        end
      end
    end
  end
  return vim.list_extend(result, M.launch_json())
end

local ended_at = -math.huge

local function end_session(session)
  local dap = require("dap")
  ended_at = vim.uv.now()
  dap.set_session(session)
  if session.config.request == "attach" then
    -- Whatever was running before stays running. Delve would keep the breakpoints, and the program
    -- would stop at the next one with nobody there to continue it.
    local none = vim.tbl_map(function()
      return {}
    end, require("dap.breakpoints").get())
    session:set_breakpoints(none, function()
      -- Delve would also leave a paused program paused.
      if session.config.type == "go" and session.stopped_thread_id then
        session:request("continue", { threadId = session.stopped_thread_id })
      end
      -- js-debug only lets go at once when its inner session, the one with the program, is closed.
      for _, child in pairs(session.children) do
        child:disconnect({ terminateDebuggee = false })
      end
      vim.defer_fn(function()
        if dap.sessions()[session.id] then
          session:disconnect({ terminateDebuggee = false })
        end
      end, next(session.children) and 200 or 0)
    end)
  else
    dap.terminate({ hierarchy = true })
  end
end

M.stop = guarded(function()
  local session = root_session()
  if session then
    end_session(session)
  elseif build then
    build:kill("sigterm")
  end
  require("dapui").close()
end)

function M.restart()
  local session = root_session()
  if not session then
    return require("dap").run_last()
  end
  if session.config.request == "attach" then
    vim.notify("Attached sessions cannot be restarted; stop with <leader>dq and attach again", WARN)
    return
  end
  local dap = require("dap")
  end_session(session)
  -- Started again by hand, because not every adapter can restart.
  local waited = 0
  local timer = assert(vim.uv.new_timer())
  timer:start(
    50,
    50,
    vim.schedule_wrap(function()
      waited = waited + 50
      if timer:is_closing() or (next(dap.sessions()) and waited < 5000) then
        return
      end
      timer:close()
      -- From the start, so a changed envFile is read again.
      dap.run_last()
    end)
  )
end

-- Where the program stopped: in the window that already shows the file, or else in one that shows
-- code, never in one of the debugger panels.
local function show_source(buffer, line, column)
  local target
  local current = vim.api.nvim_get_current_win()
  for _, window in ipairs(vim.list_extend({ current }, vim.api.nvim_tabpage_list_wins(0))) do
    if vim.api.nvim_win_get_config(window).relative == "" then
      local shown = vim.api.nvim_win_get_buf(window)
      if shown == buffer then
        target = window
        break
      elseif vim.bo[shown].buftype == "" then
        target = target or window
      end
    end
  end
  if not target then
    vim.cmd("botright vsplit")
    target = vim.api.nvim_get_current_win()
  end
  if vim.api.nvim_win_get_buf(target) ~= buffer then
    vim.api.nvim_win_set_buf(target, buffer)
  end
  -- Somebody typing in the debugger's prompt keeps typing there.
  if vim.bo[vim.api.nvim_win_get_buf(current)].filetype ~= "dap-repl" then
    vim.api.nvim_set_current_win(target)
  end
  if pcall(vim.api.nvim_win_set_cursor, target, { line, math.max(column - 1, 0) }) then
    vim.api.nvim_win_call(target, function()
      vim.cmd("normal! zv")
    end)
  end
end

function M.setup()
  local dap, dapui = require("dap"), require("dapui")
  require("dap.ext.vscode").json_decode = require("portable.jsonc").decode

  dap.adapters.python = function(callback, config)
    if config.request == "attach" then
      local connect = config.connect or config
      callback({ type = "server", host = connect.host or "127.0.0.1", port = connect.port or 5678 })
      return
    end
    -- The project's interpreter runs the private debugpy, so nothing is added to the project.
    callback({
      type = "executable",
      command = config.python or config.pythonPath or "python3",
      args = { paths.debugpy .. "/adapter" },
      options = { source_filetype = "python" },
    })
  end

  dap.adapters.lldb = function(callback, config)
    callback({
      type = "executable",
      command = paths.codelldb,
      -- CodeLLDB asks rustc how to show values, and a project can have a toolchain of its own.
      options = { cwd = config.cwd },
    })
  end

  require("dap-go").setup({ delve = { path = paths.delve } })
  local launch = dap.adapters.go
  dap.adapters.go = function(callback, config)
    if config.port then
      callback({ type = "server", host = config.host or "127.0.0.1", port = config.port })
    else
      launch(callback, config)
    end
  end

  dap.adapters["pwa-node"] = {
    type = "server",
    host = "127.0.0.1",
    port = "${port}",
    executable = { command = paths.node, args = { paths.js_debug, "${port}", "127.0.0.1" } },
  }

  -- A panic stops inside the standard library. The line that caused it says more.
  dap.listeners.before.stackTrace.portable = function(session, _, response)
    local frames = response and session.config.type == "lldb" and response.stackFrames or {}
    if not frames[1] or not frames[1].name:find("rust_panic", 1, true) then
      return
    end
    for index, frame in ipairs(frames) do
      local path = frame.source and frame.source.path
      local library = path and (path:find("/rustlib/src/", 1, true) or path:find("/registry/src/", 1, true))
      if path and not library and vim.uv.fs_stat(path) then
        response.stackFrames = vim.list_slice(frames, index)
        return
      end
    end
  end

  -- The sign of a breakpoint says whether it works, which is worth knowing before sending a request.
  local breakpoints = require("dap.breakpoints")
  dap.listeners.before.setBreakpoints.portable = function(session, _, response, request)
    if not response then
      return
    end
    if session.config.type == "pwa-node" then
      if not session.parent then
        -- The outermost js-debug session runs no code, so it rejects everything.
        response.breakpoints = {}
      elseif session.parent.config.request == "attach" and #response.breakpoints < #request.breakpoints then
        -- While js-debug connects, it calls every breakpoint rejected. Once connected it says nothing
        -- about those it already knows, so they are set anew.
        local buffer = vim.fn.bufadd(request.source.path)
        session:set_breakpoints({ [buffer] = {} })
        session:set_breakpoints(breakpoints.get(buffer))
      end
    end
    -- Without the line, nvim-dap takes the answer for all breakpoints of the file.
    for index, breakpoint in ipairs(response.breakpoints) do
      breakpoint.line = breakpoint.line or request.breakpoints[index].line
    end
  end
  dap.listeners.after.setBreakpoints.portable = function(_, _, response)
    for _, breakpoint in ipairs(response and response.breakpoints or {}) do
      if breakpoint.verified and breakpoint.id then
        -- nvim-dap only replaces the sign of a rejected breakpoint when this changes.
        breakpoints.update({ id = breakpoint.id, verified = false })
        breakpoints.update({ id = breakpoint.id, verified = true })
      end
    end
  end

  -- Asked for variables just after a continue, debugpy answers nothing at all until the thread stops
  -- again. Letting go of the program meanwhile would break its debug port for good.
  local Session = require("dap.session")
  local request = Session.request
  function Session:request(command, arguments, on_result)
    -- CodeLLDB reads a name like `note` as "not e". Its other evaluator, /nat, does not.
    if command == "evaluate" and self.config.type == "lldb" and arguments.expression:match("^not[%w_]") then
      arguments = vim.tbl_extend("force", arguments, { expression = "/nat " .. arguments.expression })
    end
    if command ~= "variables" or self.config.type ~= "python" or self.stopped_thread_id then
      return request(self, command, arguments, on_result)
    elseif not on_result then
      return nil, { variables = {} }
    end
    vim.schedule(function()
      on_result(nil, { variables = {} })
    end)
  end

  -- debugpy sometimes exits with an error code after it was told to stop. That is not worth a message.
  local notify = vim.notify
  vim.notify = function(message, ...)
    local adapter_exit = type(message) == "string" and message:find("of adapter `", 1, true)
    if not (adapter_exit and vim.uv.now() - ended_at < 5000) then
      return notify(message, ...)
    end
  end

  dap.providers.configs = { portable = configurations }
  dap.listeners.on_config.portable = function(config)
    return prepare_rust(add_env_files(config))
  end
  dap.defaults.fallback.switchbuf = show_source

  dap.listeners.after.event_initialized.portable = function()
    dapui.open()
  end
  local function close_when_done(session)
    if not session.parent then
      dapui.close()
    end
  end
  dap.listeners.before.event_terminated.portable = close_when_done
  dap.listeners.before.event_exited.portable = close_when_done
  dap.listeners.before.disconnect.portable = close_when_done

  vim.api.nvim_create_autocmd("VimLeavePre", {
    group = vim.api.nvim_create_augroup("portable_debug", {}),
    callback = function()
      local session = root_session()
      if session then
        pcall(end_session, session)
        vim.wait(3000, function()
          return next(dap.sessions()) == nil
        end, 20)
      end
    end,
  })
end

return M
