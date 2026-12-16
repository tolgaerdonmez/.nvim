-- Debugging through the key mappings. Run by tests/run.sh, which prepares a .venv and node_modules.
local driver = dofile(vim.fs.dirname(arg[0]) .. "/driver.lua")
local screen, lua, wait, keys = driver.screen, driver.lua, driver.wait, driver.keys
local start, stop, at, here = driver.start, driver.stop, driver.at, driver.here
local position, go_to, picker, windows = driver.position, driver.go_to, driver.picker, driver.windows
local fixtures = driver.fixtures
local data = vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(arg[1]))) .. "/.local/share/nvim-portable"

-- --- helpers ----------------------------------------------------------------

-- Where the debugger says the program is, which must also be where the cursor is.
local function expect_stopped(wanted)
  local now
  wait("the program to stop at " .. here(wanted), function()
    now = lua([[
      local session = require("dap").session()
      local frame = session and session.stopped_thread_id and session.current_frame
      return frame and { path = vim.fs.normalize(frame.source.path or ""), line = frame.line } or false
    ]])
    if not now then
      return false
    end
    now.path = vim.fs.relpath(driver.directory(), vim.uv.fs_realpath(now.path) or now.path) or now.path
    local cursor = position()
    return now.path == wanted.path and now.line == wanted.line and cursor.path == now.path and cursor.line == now.line
  end, 20000)
  return here(now)
end

local function expect_text(pattern)
  wait("'" .. pattern .. "' on screen", function()
    return screen():find(pattern)
  end, 15000)
end

-- Evaluates what is under the cursor with the key and reads the answer from the window it opens.
local function evaluate(place, pattern)
  lua("vim.api.nvim_win_set_cursor(0, { ... })", place.line, place.column - 1)
  keys("<Space>de")
  wait("the value", function()
    return lua(
      [[
      for _, window in ipairs(vim.api.nvim_list_wins()) do
        if vim.api.nvim_win_get_config(window).relative ~= "" then
          local lines = vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(window), 0, -1, false)
          if table.concat(lines, "\n"):find(...) then return true end
        end
      end
      return false
    ]],
      pattern
    )
  end, 15000)
  keys("0")
end

local function no_session()
  return lua([[return next(require("dap").sessions()) == nil]])
end

local function output()
  return lua([[
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
      if vim.bo[buf].filetype == "dap-repl" then
        return table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
      end
    end
    return ""
  ]])
end

-- Debuggers, and programs of the fixtures, that are still alive. allowed: a pid that should be.
local function leftovers(allowed)
  local found = {}
  for line in vim.system({ "ps", "-axo", "pid=,command=" }, { text = true }):wait().stdout:gmatch("[^\n]+") do
    local pid, command = line:match("^%s*(%d+)%s+(.+)$")
    local ours = command:find(fixtures, 1, true)
      or (
        command:find(data, 1, true)
        and (
          command:find("/delve")
          or command:find("/debugpy")
          or command:find("/js%-debug")
          or command:find("/codelldb")
        )
      )
    if
      ours
      and not command:find("debug_spec.lua", 1, true)
      and not command:find("tsserver", 1, true)
      and tonumber(pid) ~= allowed
    then
      found[#found + 1] = line
    end
  end
  return found
end

local function expect_clean(allowed)
  local left
  local ok = vim.wait(10000, function()
    left = leftovers(allowed)
    return #left == 0
  end, 200)
  assert(ok, "still running:\n" .. table.concat(left or {}, "\n"))
end

local function expect_finished(allowed)
  wait("the session to end", no_session, 30000)
  wait("the panels to close", function()
    return windows() == 1
  end)
  expect_clean(allowed)
end

local function breakpoint_at(dir, place)
  lua([[require("dap").clear_breakpoints()]])
  local target = go_to(dir, place[1], place[2])
  keys("<Space>db")
  wait("the breakpoint", function()
    return lua([[return next(require("dap.breakpoints").get()) ~= nil]])
  end)
  return target
end

local function clear_breakpoints()
  lua([[require("dap").clear_breakpoints()]])
end

-- Answers a list (Telescope) by typing part of the entry.
local function select_entry(query)
  wait("the list", function()
    return picker().ready
  end)
  driver.type_slowly(query)
  -- The list of processes is real. Never press <CR> on anything but the expected entry.
  wait("'" .. query .. "' to be selected", function()
    return lua(
      [[
        local entry = require("telescope.actions.state").get_selected_entry()
        return entry ~= nil and entry.ordinal:find(..., 1, true) ~= nil
      ]],
      query
    )
  end, 5000)
  keys("<CR>")
end

-- Answers a question by replacing the suggestion.
local function answer(prompt, reply)
  wait("the question", function()
    return screen():find(prompt, 1, true)
  end)
  vim.wait(200)
  keys("<C-u>" .. reply .. "<CR>")
  wait("the question to close", function()
    return lua("return vim.bo.filetype") ~= "DressingInput"
  end)
end

local function spawn(dir, cmd)
  return vim.system(cmd, { cwd = fixtures .. "/" .. dir, text = true, env = { PYTHONDONTWRITEBYTECODE = "1" } })
end

local function alive(process)
  return vim.uv.kill(process.pid, 0) == 0
end

local function free_port()
  local socket = assert(vim.uv.new_tcp())
  socket:bind("127.0.0.1", 0)
  local port = socket:getsockname().port
  socket:close()
  return port
end

-- Looks from outside: debugpy takes the first connection for the debugger and then closes the port.
local function listening(port)
  wait("port " .. port, function()
    return vim.system({ "lsof", "-nP", "-iTCP:" .. port, "-sTCP:LISTEN" }):wait().code == 0
  end)
end

-- Sends an order to a server of the fixtures, as another program would.
local function order(http, item, quantity)
  local url = "http://127.0.0.1:" .. http .. "/orders"
  local body = vim.json.encode({ item = item, quantity = quantity })
  local header = "content-type: application/json"
  return vim.system({ "curl", "-sS", "--max-time", "30", "-H", header, "-d", body, url }, { text = true })
end

local function expect_receipt(request, item, total, currency)
  local result = request:wait()
  assert(result.code == 0, result.stderr)
  local ok, receipt = pcall(vim.json.decode, result.stdout)
  local wanted = { item = item, total = total, currency = currency }
  assert(ok and vim.deep_equal(receipt, wanted), "the server answered " .. result.stdout)
end

-- The panels open when the debugger is connected. The sign of a breakpoint is an x until it works,
-- which takes js-debug a moment.
local function wait_for_breakpoint()
  wait("the session to start", function()
    return windows() > 1
  end)
  vim.wait(300)
  wait("the breakpoint to be accepted", function()
    return screen():find("│[BC] +%d")
  end, 10000)
end

-- Sends a request that stops in the handler, and reads a value that came with it.
local function stop_in_handler(language, http)
  local api, dir = language.api, language.dir
  local request = order(http, "lamp", 3)
  expect_stopped(at(dir, api.handler[1], api.handler[2]))
  evaluate(at(dir, api.quantity[1], api.quantity[2]), "3")
  return request
end

-- One request, from the breakpoint in the handler, through a function in another file, to the answer.
local function follow_request(language, http, total, currency)
  local api, dir = language.api, language.dir
  local request = stop_in_handler(language, http)
  keys("<Space>dsi")
  if api.entry then
    expect_stopped(at(dir, api.entry[1], api.entry[2]))
    keys("<Space>dso")
  end
  expect_stopped(at(dir, api.inner[1], api.inner[2]))
  expect_text("quantity[^\n]*3")
  keys("<Space>dc")
  expect_receipt(request, "lamp", total, currency)
end

-- Everything printed so far, without what nvim-dap always says about starts and ends.
local function unexpected_messages()
  local messages = lua([[
    local text = vim.fn.execute("messages")
    vim.cmd("messages clear")
    return text
  ]])
  for _, known in ipairs({
    "starting debug session[^\n]*",
    "Session terminated",
    "Debug adapter disconnected",
    "ECONNRESET",
  }) do
    messages = messages:gsub(known, "")
  end
  return messages:find("%S") and vim.trim(messages)
end

-- A failed test must not leave a session behind for the next one.
-- expected: part of the one message a test is about.
local function test(name, fn, expected)
  driver.test(name, function()
    local ok, result = pcall(fn)
    if ok then
      local messages = unexpected_messages()
      ok = not messages or expected and messages:find(expected)
      result = ok and result or not ok and "printed: " .. messages or nil
    end
    if not ok then
      pcall(lua, [[require("portable.debug").stop() require("dap").clear_breakpoints()]])
      pcall(wait, "the session to end", no_session, 5000)
      pcall(unexpected_messages)
      error(result, 0)
    end
    return result
  end)
end

-- --- the languages ----------------------------------------------------------

local languages = {
  {
    dir = "python",
    file = "app.py",
    call = { "app.py", "answer = double" },
    inside = { "app.py", "result = value" },
    after = { "app.py", "return result" },
    variable = { "app.py", "start)" },
    print = { "app.py", 'print("answer"' },
    unit_test = { "test_app.py", "assert double(value)" },
    test_value = { "test_app.py", "value) ==" },
    api = {
      handler = { "api/main.py", "amount = total" },
      quantity = { "api/main.py", "quantity)" },
      inner = { "api/pricing.py", "price =" },
      same_item = 'order.item == "lamp"',
      attach = {
        {
          name = "a port",
          command = function(port, http)
            local debugpy = data .. "/tools/debugpy/src/debugpy"
            local python = ".venv/bin/python"
            return { python, debugpy, "--listen", port, "-m", "uvicorn", "api.main:app", "--port", http }
          end,
        },
      },
    },
  },
  {
    dir = "go",
    file = "main.go",
    call = { "main.go", "answer := double" },
    entry = { "main.go", "func double" },
    inside = { "main.go", "result := value" },
    after = { "main.go", "return result" },
    variable = { "main.go", "start)" },
    print = { "main.go", 'fmt.Println("answer"' },
    unit_test = { "main_test.go", "if double(value)" },
    test_value = { "main_test.go", "value) !=" },
    api = {
      handler = { "api/main.go", "amount := pricing" },
      quantity = { "api/main.go", "Quantity)" },
      entry = { "pricing/pricing.go", "func Total" },
      inner = { "pricing/pricing.go", "price, err" },
      same_item = 'body.Item == "lamp"',
      attach = {
        {
          name = "a process",
          choice = "Process",
          process = true,
          command = function(_, http)
            return { fixtures .. "/go/debugged-api", "--port", http }
          end,
        },
        {
          name = "a port",
          choice = "Port",
          command = function(port, http)
            local listen = "127.0.0.1:" .. port
            local dlv = { data .. "/tools/delve/dlv", "debug", "--headless", "--accept-multiclient", "--continue" }
            return vim.list_extend(dlv, { "--listen", listen, "./api", "--", "--port", http })
          end,
        },
      },
    },
    prepare = function()
      local build = vim
        .system(
          { "go", "build", "-gcflags=all=-N -l", "-o", "debugged-api", "./api" },
          { cwd = fixtures .. "/go", text = true }
        )
        :wait()
      assert(build.code == 0, build.stderr)
    end,
  },
  {
    dir = "rust",
    file = "app/src/main.rs",
    call = { "app/src/main.rs", "let answer" },
    inside = { "app/src/main.rs", "let result" },
    after = { "app/src/main.rs", "assert!(" },
    variable = { "app/src/main.rs", "start);" },
    print = { "app/src/main.rs", 'println!("answer' },
    unit_test = { "app/src/main.rs", "let total = double(value)" },
    test_value = { "app/src/main.rs", "value);" },
    api = {
      handler = { "api/src/main.rs", "let amount" },
      quantity = { "api/src/main.rs", "quantity)" },
      inner = { "api/src/pricing.rs", "let price" },
      same_item = 'order.item == "lamp"',
      attach = {
        {
          name = "a process",
          process = true,
          command = function(_, http)
            return { fixtures .. "/rust/target/debug/api", "--port", http }
          end,
        },
      },
    },
  },
  {
    dir = "typescript",
    file = "src/app.ts",
    call = { "src/app.ts", "const answer" },
    inside = { "src/app.ts", "const result" },
    -- The code tsx generates reports its return at the closing bracket.
    after = { "src/app.ts", "};" },
    variable = { "src/app.ts", "start)" },
    value = "price: 21",
    print = { "src/app.ts", 'console.log("answer"' },
    unit_test = { "src/app.test.ts", "expect(double({ price: value" },
    test_value = { "src/app.test.ts", "value })" },
    api = {
      handler = { "src/api/server.ts", "const amount" },
      quantity = { "src/api/server.ts", "quantity)" },
      inner = { "src/api/pricing.ts", "const price" },
      same_item = 'order.item === "lamp"',
      attach = {
        {
          name = "a port",
          choice = "Port",
          command = function(port, http)
            return { "node_modules/.bin/tsx", "--inspect=" .. port, "src/api/server.ts", "--port", http }
          end,
        },
      },
    },
  },
  {
    dir = "javascript",
    file = "app.js",
    call = { "app.js", "const answer" },
    inside = { "app.js", "const result" },
    after = { "app.js", "return result" },
    variable = { "app.js", "start)" },
    print = { "app.js", 'console.log("answer"' },
    unit_test = { "app.test.js", "expect(double(value" },
    test_value = { "app.test.js", "value))" },
    api = {
      handler = { "api/server.js", "const amount" },
      quantity = { "api/server.js", "quantity)" },
      inner = { "api/pricing.js", "const price" },
      same_item = 'order.item === "lamp"',
      attach = {
        {
          name = "a port",
          choice = "Port",
          command = function(port, http)
            return { "node", "--inspect=" .. port, "api/server.js", "--port", http }
          end,
        },
        {
          name = "a process",
          choice = "Process",
          process = true,
          command = function(_, http)
            return { "node", "api/server.js", "--port", http }
          end,
        },
      },
    },
  },
}

-- ONLY=python limits the run to one language.
local only = vim.env.ONLY or ""
for _, language in
  ipairs(vim.tbl_filter(function(entry)
    return only == "" or entry.dir == only
  end, languages))
do
  local dir = language.dir
  local function place(spec)
    return at(dir, spec[1], spec[2])
  end
  local function named(suffix)
    return dir .. ": " .. suffix
  end
  local value = language.value or "21"
  if language.prepare then
    language.prepare()
  end

  start(dir, { language.file })

  test(named("<leader>dr stops at a breakpoint and shows the variable"), function()
    local call = breakpoint_at(dir, language.call)
    keys("<Space>dr")
    local where = expect_stopped(call)
    expect_text("start[^\n]*" .. value)
    evaluate(place(language.variable), value)
    return where
  end)

  test(named("step into, over and out"), function()
    expect_stopped(place(language.call))
    keys("<Space>dsi")
    -- Delve stops on the function line first.
    if language.entry then
      expect_stopped(place(language.entry))
      keys("<Space>dso")
    end
    expect_stopped(place(language.inside))
    keys("<Space>dso")
    expect_stopped(place(language.after))
    expect_text("result[^\n]*42")
    keys("<Space>dsu")
    wait("the caller", function()
      local now = position()
      return now.line == place(language.call).line or now.line == place(language.print).line
    end)
  end)

  test(named("<leader>dc runs to the end and leaves nothing behind"), function()
    keys("<Space>dc")
    expect_finished()
    assert(output():find("answer 42", 1, true), "output was: " .. output())
  end)

  test(named("<leader>dR restarts, <leader>dq stops"), function()
    local call = breakpoint_at(dir, language.call)
    keys("<Space>dr")
    expect_stopped(call)
    keys("<Space>dso")
    expect_stopped(place(language.print))
    keys("<Space>dR")
    expect_stopped(call)
    keys("<Space>dq")
    expect_finished()
  end)

  test(named("conditional breakpoint and run to cursor"), function()
    clear_breakpoints()
    local inside, print_line = go_to(dir, language.inside[1], language.inside[2]), place(language.print)
    keys("<Space>dB")
    answer("Stop when", language.value and "item.price == 21" or "value == 21")
    wait("the breakpoint", function()
      return lua([[return next(require("dap.breakpoints").get()) ~= nil]])
    end)
    keys("<Space>dr")
    expect_stopped(inside)
    go_to(dir, language.print[1], language.print[2])
    keys("<Space>dg")
    expect_stopped(print_line)
    keys("<Space>dq")
    expect_finished()
    clear_breakpoints()
  end)

  test(named("<leader>dpr debugs the test under the cursor"), function()
    local target = breakpoint_at(dir, language.unit_test)
    keys("<Space>dpr")
    local where = expect_stopped(target)
    evaluate(place(language.test_value), "100")
    keys("<Space>dc")
    expect_finished()
    clear_breakpoints()
    return where
  end)

  for _, attach in
    ipairs(vim.tbl_filter(function(entry)
      -- The macOS sandbox that blocks the network also blocks ps, which lists the processes.
      return not (driver.offline and entry.process and vim.fn.has("mac") == 1)
    end, language.api.attach))
  do
    test(named("follow a request through a running server, attached to " .. attach.name), function()
      local port, http = tostring(free_port()), tostring(free_port())
      local server = spawn(dir, attach.command(port, http))
      local ok, err = pcall(function()
        listening(http)
        expect_receipt(order(http, "pencil", 1), "pencil", 10, "EUR")
        breakpoint_at(dir, language.api.handler)
        -- Twice, because letting go must not be the end of it. The second time in the middle of a request.
        for _, paused in ipairs({ false, true }) do
          keys("<Space>dA")
          if attach.choice then
            select_entry(attach.choice)
          end
          if attach.process then
            vim.wait(500)
            select_entry(tostring(server.pid))
          else
            answer("Port", port)
          end
          wait_for_breakpoint()
          local request = paused and stop_in_handler(language, http)
          if not paused then
            follow_request(language, http, 30, "EUR")
          end
          keys("<Space>dq")
          wait("the session to end", no_session)
          if request then
            expect_receipt(request, "lamp", 30, "EUR")
          end
          assert(alive(server), "the server was stopped as well")
          -- The breakpoint is still set in Neovim, but nobody is there to continue.
          expect_receipt(order(http, "lamp", 2), "lamp", 20, "EUR")
          go_to(dir, language.api.handler[1], language.api.handler[2])
        end
      end)
      clear_breakpoints()
      server:kill("sigterm")
      server:wait(5000)
      expect_clean()
      assert(ok, err)
    end)
  end

  test(named("launch.json starts a server with arguments, env and envFile"), function()
    local http = tostring(free_port())
    local path = fixtures .. "/" .. dir .. "/.vscode/launch.json"
    local original = vim.fn.readfile(path)
    vim.fn.writefile(
      vim.tbl_map(function(line)
        return (line:gsub("8000", http))
      end, original),
      path
    )
    clear_breakpoints()
    local handler = go_to(dir, language.api.handler[1], language.api.handler[2])
    keys("<Space>dB")
    answer("Stop when", language.api.same_item)
    wait("the breakpoint", function()
      return lua([[return next(require("dap.breakpoints").get()) ~= nil]])
    end)
    keys("<Space>da")
    select_entry("API")
    vim.fn.writefile(original, path)
    wait_for_breakpoint()
    listening(http)
    -- The condition does not hold, so this one passes.
    expect_receipt(order(http, "pencil", 1), "pencil", 12, "USD")
    follow_request(language, http, 36, "USD")
    keys("<Space>dq")
    expect_finished()
    clear_breakpoints()
    return here(handler)
  end)

  stop()

  driver.test(named("quitting Neovim in the middle ends the program too"), function()
    start(dir, { language.file })
    breakpoint_at(dir, language.call)
    keys("<Space>dr")
    expect_stopped(place(language.call))
    stop()
    expect_clean()
  end)
end

-- --- special cases ----------------------------------------------------------

start("typescript", { "src/app.ts" })

test("typescript: compiled output stops in the TypeScript source", function()
  local call = breakpoint_at("typescript", { "src/app.ts", "const answer" })
  keys("<Space>dc")
  select_entry("Compiled: dist")
  local where = expect_stopped(call)
  expect_text("price: 21")
  keys("<Space>dc")
  expect_finished()
  return where
end)

test("typescript: <leader>da runs a launch.json entry", function()
  keys("<Space>da")
  select_entry("Compiled app")
  local where = expect_stopped(at("typescript", "src/app.ts", "const answer"))
  keys("<Space>dq")
  expect_finished()
  return where
end)

test("a key without a debugger explains itself", function()
  lua("vim.cmd.edit('tsconfig.json')")
  keys("<Space>dr")
  expect_text("No debugger for this kind of file")
  lua("vim.cmd.edit('src/app.ts')")
  lua("vim.api.nvim_win_set_cursor(0, { 1, 0 })")
  keys("<Space>dpr")
  expect_text("The cursor is not in a test")
end, "The cursor is not in a test")

test("<leader>d still shows line diagnostics, after the wait", function()
  lua("vim.cmd.edit('src/api/pricing.ts')")
  driver.wait_for_server("ts_ls")
  keys("ggOconst broken: number = 'text';<Esc>")
  wait("a diagnostic", function()
    -- The server may report a hint about the same line first.
    return lua("return #vim.diagnostic.get(0, { severity = vim.diagnostic.severity.ERROR })") > 0
  end)
  for _, lhs in ipairs({ "<Space>d", "<Space>dd" }) do
    keys(lhs)
    wait("the message after " .. lhs, function()
      return screen():find("not assignable", 1, true)
    end, 5000)
    keys("j")
    wait("the message to close", function()
      return not screen():find("not assignable", 1, true)
    end)
    keys("gg")
  end
  lua("vim.cmd('edit!')")
end)
stop()

start("python", { "shop/report.py" })

test("python: a file inside a package finds its package", function()
  local target = breakpoint_at("python", { "shop/report.py", "print" })
  keys("<Space>dr")
  local where = expect_stopped(target)
  expect_text("total[^\n]*42")
  keys("<Space>dc")
  expect_finished()
  return where
end)

test("python: a .venv that appears later is used", function()
  local venv = fixtures .. "/python/.venv"
  assert(vim.uv.fs_rename(venv, venv .. "-away"))
  keys("<Space>dr")
  expect_text("No %.venv found for report%.py")
  assert(no_session())
  assert(vim.uv.fs_rename(venv .. "-away", venv))
  keys("<Space>dr")
  expect_stopped(at("python", "shop/report.py", "print"))
  keys("<Space>dq")
  expect_finished()
end, "No %.venv found")

driver.test("python: the project did not get debugpy", function()
  assert(#vim.fn.glob(fixtures .. "/python/.venv/lib/python*/site-packages/debugpy*", true, true) == 0)
  for _, name in ipairs({ "pyproject.toml", "uv.lock" }) do
    local text = table.concat(vim.fn.readfile(fixtures .. "/python/" .. name), "\n")
    assert(not text:find("debugpy"), name .. " mentions debugpy")
  end
end)
stop()

start("rust", { "app/src/orders.rs" })

test("rust: String, Vec, Option and struct are readable", function()
  local target = breakpoint_at("rust", { "app/src/orders.rs", "let total" })
  keys("<Space>dpr")
  local where = expect_stopped(target)
  for name, value in pairs({
    ["order ="] = 'item[^\n]*"lamp".*quantity[^\n]*3',
    ["sizes ="] = "7[^\n]*8[^\n]*9",
    ["note ="] = 'Some[^\n]*"fragile"',
    ["missing:"] = "None",
  }) do
    evaluate(at("rust", "app/src/orders.rs", name), value)
  end
  keys("<Space>dq")
  expect_finished()
  return where
end)

test("rust: a panic stops at the line that caused it", function()
  clear_breakpoints()
  local target = go_to("rust", "app/src/orders.rs", "assert_eq!(super")
  keys("<Space>dpr")
  local where = expect_stopped(target)
  keys("<Space>dc")
  expect_finished()
  return where
end)

test("rust: a library file asks which binary, a restart does not", function()
  local target = breakpoint_at("rust", { "app/src/bin/report.rs", "let order" })
  lua("vim.cmd.edit('app/src/orders.rs')")
  keys("<Space>dr")
  select_entry("report")
  local where = expect_stopped(target)
  keys("<Space>dso")
  keys("<Space>dR")
  expect_stopped(target)
  keys("<Space>dq")
  expect_finished()
  return where
end)

test("rust: a failed build shows why", function()
  local path = fixtures .. "/rust/app/src/bin/report.rs"
  local original = vim.fn.readfile(path)
  vim.fn.writefile({ "fn main() {", "    let total: u32 = missing;", "}" }, path)
  lua("vim.cmd('silent edit! app/src/bin/report.rs')")
  keys("<Space>dr")
  expect_text("cannot find value `missing`")
  assert(no_session())
  keys("q")
  wait("the errors to close", function()
    return windows() == 1
  end)
  vim.fn.writefile(original, path)
  lua("vim.cmd('silent edit!')")
  local target = breakpoint_at("rust", { "app/src/bin/report.rs", "let order" })
  keys("<Space>dr")
  expect_stopped(target)
  keys("<Space>dq")
  expect_finished()
end, "The build failed")
stop()

-- Neovim opened above the projects, as in a monorepo.
start(".", { "go/main.go" })

test("go: works from a directory outside the module", function()
  local target = breakpoint_at("go", { "main.go", "answer := double" })
  target.path = "go/" .. target.path
  keys("<Space>dr")
  local where = expect_stopped(target)
  keys("<Space>dc")
  expect_finished()
  local test_target = breakpoint_at("go", { "main_test.go", "if double(value)" })
  test_target.path = "go/" .. test_target.path
  keys("<Space>dpr")
  expect_stopped(test_target)
  keys("<Space>dq")
  expect_finished()
  return where
end)
stop()

driver.test("no debug binaries are left in the Go project", function()
  local files = vim.fn.glob(fixtures .. "/go/**/__debug_bin*", true, true)
  assert(#files == 0, vim.inspect(files))
end)

driver.finish()
