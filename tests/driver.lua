-- Drives the installed config the way a person does: a real terminal UI, real key presses.
-- Shared by spec.lua and debug_spec.lua; arguments: <nvp> <copy of the fixtures> [offline]
local nvp, fixtures, offline = arg[1], vim.uv.fs_realpath(arg[2]), arg[3] == "offline"
local api = vim.api
local failures, passes = 0, 0
local session

-- --- talking to the Neovim under test ---------------------------------------

local function screen()
  return table.concat(api.nvim_buf_get_lines(session.terminal, 0, -1, false), "\n")
end

local function lua(code, ...)
  -- At a prompt Neovim answers nothing but this, so asking for more would hang forever.
  local mode = vim.rpcrequest(session.channel, "nvim_get_mode")
  assert(not mode.blocking, "Neovim is waiting at a prompt:\n" .. screen())
  return vim.rpcrequest(session.channel, "nvim_exec_lua", code, { ... })
end

local function wait(what, fn, timeout)
  local value
  local ok = vim.wait(timeout or 30000, function()
    value = fn()
    return value
  end, 30)
  if not ok then
    error(("timed out waiting for %s\n--- screen ---\n%s"):format(what, screen()), 0)
  end
  return value
end

local function keys(text)
  local mode = vim.rpcrequest(session.channel, "nvim_get_mode")
  assert(not mode.blocking, "Neovim is waiting at a prompt:\n" .. screen())
  vim.rpcrequest(session.channel, "nvim_input", text)
end

-- One key at a time, for things that react while you type.
local function type_slowly(text)
  for character in text:gmatch(".") do
    keys(character)
    vim.wait(40)
  end
end

local function start(dir, files, env)
  local socket = vim.fn.tempname()
  -- Neovim leaves /tmp and /private out of the recent files by default, and the fixtures live there.
  local cmd = { nvp, "--listen", socket, "--cmd", "set shada='100,<50,s10,h" }
  if offline then
    if vim.fn.has("mac") == 1 then
      cmd = vim.list_extend({ "/usr/bin/sandbox-exec", "-f", vim.fs.dirname(arg[0]) .. "/offline.sb" }, cmd)
    else
      local loopback = 'ip link set lo up; exec "$@"'
      cmd = vim.list_extend({ "unshare", "--map-root-user", "--net", "sh", "-c", loopback, "sh" }, cmd)
    end
  end
  vim.list_extend(cmd, files or {})
  local buf = api.nvim_create_buf(false, true)
  api.nvim_win_set_buf(0, buf)
  session = { terminal = buf, dir = vim.fs.normalize(fixtures .. "/" .. dir):gsub("/%.$", "") }
  session.job = vim.fn.jobstart(cmd, { term = true, width = 150, height = 45, cwd = session.dir, env = env })
  assert(session.job > 0, "could not start " .. cmd[1])
  session.channel = wait("the editor to listen", function()
    local ok, channel = pcall(vim.fn.sockconnect, "pipe", socket, { rpc = true })
    return ok and channel > 0 and channel
  end)
  wait("the editor to finish starting", function()
    return lua("return vim.v.vim_did_enter == 1 and vim.g.colors_name ~= nil")
  end)
end

local function stop()
  local messages = vim.trim(lua("return vim.fn.execute('messages')"))
  lua("for _, c in ipairs(vim.lsp.get_clients()) do c:stop(true) end")
  vim.rpcnotify(session.channel, "nvim_command", "qall!")
  vim.fn.jobwait({ session.job }, 5000)
  vim.fn.jobstop(session.job)
  return messages
end

-- Icons from a Nerd Font live in the private use areas; none may show up in plain mode.
local function assert_plain_text()
  for _, code in ipairs(vim.fn.str2list(screen())) do
    local private = (code >= 0xE000 and code <= 0xF8FF) or code >= 0xF0000
    assert(not private, ("Nerd Font glyph U+%X on screen:\n%s"):format(code, screen()))
  end
end

local function test(name, fn)
  local began = vim.uv.hrtime()
  local ok, detail = xpcall(function()
    local result = fn()
    assert_plain_text()
    return result
  end, function(err)
    return type(err) == "string" and err or vim.inspect(err)
  end)
  passes, failures = passes + (ok and 1 or 0), failures + (ok and 0 or 1)
  local ms = (vim.uv.hrtime() - began) / 1e6
  print(("%s  %-62s %5d ms%s"):format(ok and "ok  " or "FAIL", name, ms, detail and ("  " .. tostring(detail)) or ""))
  if not ok then
    -- Do not let an open picker or prompt spoil the next test.
    pcall(vim.rpcrequest, session.channel, "nvim_input", "<Esc><Esc>")
    vim.wait(300)
  end
end

-- --- helpers for what is on screen ------------------------------------------

-- Line and column (1-based) of the nth occurrence of some text in a fixture.
local function at(dir, path, text, nth)
  local seen = 0
  for number, line in ipairs(vim.fn.readfile(fixtures .. "/" .. dir .. "/" .. path)) do
    local column = line:find(text, 1, true)
    if column then
      seen = seen + 1
      if seen == (nth or 1) then
        return { path = path, line = number, column = column }
      end
    end
  end
  error(("%s not found in %s/%s"):format(text, dir, path))
end

local function here(position)
  return (position.path or "?") .. ":" .. (position.line or "?")
end

local function position()
  local result = lua([[
    local cursor = vim.api.nvim_win_get_cursor(0)
    return { path = vim.api.nvim_buf_get_name(0), line = cursor[1], column = cursor[2] + 1 }
  ]])
  result.path = vim.fs.relpath(session.dir, result.path) or result.path
  return result
end

local function expect_position(wanted)
  wait("the cursor to reach " .. here(wanted), function()
    local now = position()
    return now.path == wanted.path and now.line == wanted.line
  end)
end

-- Opens a file and puts the cursor on some text, ready to press keys.
local function go_to(dir, path, text, nth)
  local target = at(dir, path, text, nth)
  lua("vim.cmd.edit(vim.fn.fnameescape(...))", fixtures .. "/" .. dir .. "/" .. path)
  lua("vim.api.nvim_win_set_cursor(0, { ... })", target.line, target.column - 1)
  return target
end

local function wait_for_server(name)
  wait(name .. " to attach", function()
    return lua("local c = vim.lsp.get_clients({ bufnr = 0, name = ... })[1] return c and c.initialized or false", name)
  end)
end

local function picker()
  local state = lua([[
    if vim.bo.filetype ~= "TelescopePrompt" then return { open = false } end
    local actions = require("telescope.actions.state")
    local current = actions.get_current_picker(vim.api.nvim_get_current_buf())
    local function plain(entry)
      return entry and {
        path = vim.fn.fnamemodify(tostring(entry.filename or entry.path or entry.value), ":p"),
        line = entry.lnum,
        symbol = entry.symbol_name,
      }
    end
    local items = {}
    if current and current.manager then
      for entry in current.manager:iter() do items[#items + 1] = plain(entry) end
    end
    -- For a few milliseconds after opening, the picker is not ready for keys yet.
    local ready = vim.api.nvim_get_mode().mode == "i"
    return { open = true, ready = ready, items = items, selected = plain(actions.get_selected_entry()) }
  ]])
  for _, item in ipairs(vim.list_extend({ state.selected }, state.items or {})) do
    item.path = vim.fs.relpath(session.dir, item.path) or item.path
  end
  return state
end

local function matches(item, wanted)
  return item and item.path == wanted.path and (not wanted.line or item.line == wanted.line)
end

-- Waits for an entry, walks to it with <C-j>, and opens it.
local function choose(wanted)
  wait("a result at " .. here(wanted), function()
    for _, item in ipairs(picker().items or {}) do
      if matches(item, wanted) then
        return true
      end
    end
  end)
  for _ = 1, 50 do
    if matches(picker().selected, wanted) then
      keys("<CR>")
      wait("the picker to close", function()
        return not picker().open
      end)
      return
    end
    keys("<C-j>")
    vim.wait(40)
  end
  error("could not select " .. here(wanted) .. "\n" .. screen(), 0)
end

-- Waits until the picker lists exactly these places, no more and no fewer.
local function expect_items(wanted)
  local function list(items)
    local result = vim.tbl_map(here, items)
    table.sort(result)
    return table.concat(result, " ")
  end
  local expected, actual = list(wanted), ""
  local ok = pcall(wait, "results", function()
    actual = list(picker().items or {})
    return actual == expected
  end, 15000)
  assert(ok, ("expected %s\nfound    %s"):format(expected, actual))
  return #wanted .. " results"
end

local function close_picker()
  wait("the picker to accept keys", function()
    return picker().ready
  end)
  -- Not <C-c>: while Neovim is busy that interrupts the work instead of reaching the picker.
  keys("<Esc><Esc>")
  wait("the picker to close", function()
    return not picker().open
  end)
end

local function windows()
  return lua([[
    return #vim.tbl_filter(function(w) return vim.api.nvim_win_get_config(w).relative == "" end, vim.api.nvim_list_wins())
  ]])
end

print(offline and "# networking is blocked for the editor and everything it starts" or "# online")

return {
  fixtures = fixtures,
  offline = offline,
  screen = screen,
  lua = lua,
  wait = wait,
  keys = keys,
  type_slowly = type_slowly,
  start = start,
  stop = stop,
  test = test,
  at = at,
  here = here,
  position = position,
  expect_position = expect_position,
  go_to = go_to,
  wait_for_server = wait_for_server,
  picker = picker,
  choose = choose,
  expect_items = expect_items,
  close_picker = close_picker,
  windows = windows,
  directory = function()
    return session.dir
  end,
  finish = function()
    print(("\n%d passed, %d failed"):format(passes, failures))
    os.exit(failures == 0 and 0 or 1)
  end,
}
