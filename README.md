# .nvim

A small, pinned Neovim setup for reading, navigating and debugging code: fuzzy search, symbols,
definitions, references and a debugger for TypeScript, JavaScript, Go, Rust and Python, plus syntax
highlighting for those and SQL, JSON, YAML, TOML, Bash, Markdown, Lua, Dockerfile, HTML, CSS, Make,
Protocol Buffers, GraphQL, HCL/Terraform, diffs and commit messages. SQL is also highlighted in
`` sql`...` `` strings of TypeScript and JavaScript.

It lives next to an existing Neovim setup and never touches it.

## Install

```sh
git clone https://github.com/tolgaerdonmez/.nvim ~/.nvim
~/.nvim/install.sh
```

Then run `nvp` instead of `nvim`. Keep the clone: the configuration is used straight from it.

The installer says what it is going to do and asks first (`--yes` skips the question). Running it
again is safe: it only does what is missing, and puts back anything that moved off its pin.

What has to be on the machine:

- **git, make and a C compiler.** On macOS these are Apple's Command Line Tools; the installer
  offers to open their installer.
- **Go 1.21 or newer**, for Go projects only. On macOS the installer offers `brew install go`.
  `--without-go` skips Go support.
- **A Rust toolchain with its sources**, for Rust projects only: `cargo` and `rustc` in `PATH`, for
  example from [rustup](https://rustup.rs), and then `rustup component add rust-src`. It can also follow
  later. `--without-rust` skips Rust support. On Linux the installer needs `unzip` for it.
- **[uv](https://docs.astral.sh/uv/)**, for debugging Python projects only.

**On macOS, turn on Developer Mode** if you debug Go or Rust. Without it, macOS asks for your password when the
debugger takes control of a program: the first time, and again some hours later. An administrator turns
it on once:

```sh
sudo DevToolsSecurity -enable
```

This shows whether it is on:

```sh
DevToolsSecurity -status
```

Everything else is downloaded as a private, pinned copy into `~/.local/share/nvim-portable`
(about 700 MB, of which Rust is 180 MB), including Neovim itself. After that, nothing is downloaded or
updated at startup, and it works without a network. The exception is a Rust project: opening it makes
Cargo fetch the crates it depends on and run their build scripts, as in any editor with rust-analyzer.

macOS on Apple silicon is tested. Intel Macs and Linux (glibc) use the same script but are untested.

## Check

```sh
~/.nvim/install.sh check
```

Prints PASS or FAIL for every tool, plugin pin, language, language server and debugger. It opens small
sample projects, really jumps between their files and really stops at a breakpoint.

## Uninstall

```sh
~/.nvim/install.sh uninstall
```

Removes everything the installer created. The clone and Homebrew packages stay.

## Keys

Leader is space. Press it and wait to see a menu.

| Key | What it does |
| --- | --- |
| `<leader>ff` | Find a file by name |
| `<leader>fs` | Search text in the project |
| `gD` | Go to definition |
| `<C-o>` / `<C-i>` | Jump back / forward |
| `gR` | List references (every place except the current line) |
| `<leader>fS` | Find a symbol anywhere in the project |
| `<leader>fo` | Symbols in this file (`<leader>fm`: functions, methods and classes only) |
| `<leader>fc` | Search the word under the cursor in the project |
| `K` | Documentation and type under the cursor |
| `gd` / `ghd` | Definition in a vertical / horizontal split |
| `gi` / `gt` | Implementations (not for Python) / type definition |
| `<leader>fr` | Recent files |
| `<leader>ee` / `<leader>ef` | File tree / show this file in the tree |
| `]m` `[m`, `]c` `[c` | Next/previous function, class (`;` and `,` repeat) |
| `]d` `[d`, `<leader>xx` | Next/previous problem, list of all problems |
| `<leader>cs` / `<leader>cl` | Side panel with symbols / references |
| `<C-h/j/k/l>` | Move between splits |
| `<leader>sv` `sh` `se` `sx` `sm` | Split right, split down, equal sizes, close, maximize |
| `]h` `[h`, `<leader>hp`, `<leader>hb` | Next/previous git change, preview it, blame the line |
| `<leader>rn` / `<leader>ca` | Rename / code actions |

In a search window: `<C-j>` / `<C-k>` move, `<CR>` opens, `<C-v>` opens in a split, `<Tab>` marks,
`<C-q>` sends the marked entries (or all of them) to a list that stays open, `<C-c>` closes.

`<leader>fS` needs a file of that language to be open. The status line shows the language server
with a spinner while it is still loading, and a tick once it is ready. A large Rust project can take a
while the first time; `gD` and the like wait for it.

Text search takes regular expressions, so a literal `(` is typed as `\(`.

No key needs Option/Alt.

## Debugging

The keys are the same in every language.

| Key | What it does |
| --- | --- |
| `<leader>db` / `<leader>dB` | Breakpoint / breakpoint with a condition |
| `<leader>dr` | Debug this file (Go: this package main, Rust: this binary) |
| `<leader>dpr` | Debug the test under the cursor |
| `<leader>dA` | Attach to a running program |
| `<leader>da` | Choose an entry of `.vscode/launch.json` |
| `<leader>dc` | Continue, or choose what to start |
| `<leader>dso` / `dsi` / `dsu` | Step over / into / out |
| `<leader>dg` | Run to the cursor |
| `<leader>de` | Value under the cursor, or of the selection |
| `<leader>dR` / `<leader>dq` | Restart / stop (an attached program keeps running) |
| `<leader>du` | Show or hide the panels |

`F5`, `F10` and `F11` also continue, step over and step into.

`<leader>d` alone shows the problem on the current line. Because it is also the start of these keys it
waits half a second; `<leader>dd` does the same at once.

| Language | Starts with | Tests | Attach to |
| --- | --- | --- | --- |
| Python | the nearest `.venv`, as made by `uv sync` | pytest | a port |
| Go | Delve | `go test`, including `t.Run` | a process or a port |
| Rust | `cargo build` and CodeLLDB; asks when several binaries are possible | `#[test]`, `#[tokio::test]` and the like | a process |
| TypeScript | tsx, or the compiled file through its source map (`<leader>dc`) | vitest, jest | a process or a port |
| JavaScript | node | vitest, jest | a process or a port |

Nothing is added to the project. Python needs 3.10 or newer. `preLaunchTask` in `launch.json` is
ignored. For Go and Rust on macOS, see Developer Mode under [Install](#install).

When a Rust build fails, its errors open in a window; `q` closes it. A panic stops at the line that
caused it.

## Debug a running server

This needs no test: run the server, send it a real request, and follow that request through the code.

1. Start the server so that a debugger can attach, with one of the commands below.
2. Open the handler in `nvp` and set a breakpoint with `<leader>db`.
3. Attach with `<leader>dA`. The sign next to the line is `B` when the breakpoint works. An `x` means it
   does not, or not yet: wait for the `B` before sending anything.
4. Send the request from another terminal, with `curl` or from the app itself.
5. Neovim stops in the handler. `<leader>de` shows a value, `<leader>dsi` goes into the next function,
   also in another file, and `<leader>dso` goes to the next line.
6. `<leader>dc` lets the request finish.
7. `<leader>dq` lets go of the server. It keeps running, and you can attach again.

### Start commands

Replace the module, path and port with your own.

**Python**, here FastAPI with uvicorn. Attach to port 5678:

```sh
uv run python ~/.local/share/nvim-portable/tools/debugpy/src/debugpy --listen 5678 -m uvicorn api.main:app --port 8000
```

A Python server that was started without this cannot be attached to.

**Go**, started by the debugger. Attach to port 2345. The server's own arguments follow `--`:

```sh
~/.local/share/nvim-portable/tools/delve/dlv debug --headless --accept-multiclient --continue --listen 127.0.0.1:2345 ./api -- --port 8000
```

**Go**, already running. Attach to the process. Build it like this, so that every variable can be read:

```sh
go build -gcflags='all=-N -l' -o /tmp/api ./api && /tmp/api --port 8000
```

**Rust**. Attach to the process. A normal build is right, a `--release` build is not:

```sh
cargo build --bin api && ./target/debug/api --port 8000
```

**TypeScript**, with tsx installed in the project. Attach to port 9229:

```sh
npx tsx --inspect src/api/server.ts --port 8000
```

**JavaScript**. Attach to port 9229:

```sh
node --inspect api/server.js --port 8000
```

A Node server that was started without `--inspect` can be attached to as a process.

### Start the server from Neovim

The other way round: `<leader>da` starts an entry of `.vscode/launch.json` under the debugger, with
arguments, environment variables and an env file. `<leader>dR` starts it again and `<leader>dq` stops it.

```json
{
  "version": "0.2.0",
  "configurations": [
    {
      "name": "Python API",
      "type": "debugpy",
      "request": "launch",
      "module": "uvicorn",
      "args": ["api.main:app", "--port", "8000"],
      "env": { "CURRENCY": "USD" },
      "envFile": "${workspaceFolder}/api.vars"
    },
    {
      "name": "Go API",
      "type": "go",
      "request": "launch",
      "program": "${workspaceFolder}/api",
      "cwd": "${workspaceFolder}",
      "args": ["--port", "8000"],
      "env": { "CURRENCY": "USD" },
      "envFile": "${workspaceFolder}/api.vars"
    },
    {
      "name": "Rust API",
      "type": "lldb",
      "request": "launch",
      "cargo": { "args": ["build", "--bin=api"] },
      "args": ["--port", "8000"],
      "env": { "CURRENCY": "USD" },
      "envFile": "${workspaceFolder}/api.vars"
    },
    {
      "name": "TypeScript API",
      "type": "node",
      "request": "launch",
      "runtimeExecutable": "tsx",
      "program": "${workspaceFolder}/src/api/server.ts",
      "args": ["--port", "8000"],
      "env": { "CURRENCY": "USD" },
      "envFile": "${workspaceFolder}/api.vars"
    },
    {
      "name": "JavaScript API",
      "type": "node",
      "request": "launch",
      "program": "${workspaceFolder}/api/server.js",
      "args": ["--port", "8000"],
      "env": { "CURRENCY": "USD" },
      "envFile": "${workspaceFolder}/api.vars"
    }
  ]
}
```

`envFile` can have any name. It holds lines like `PRICE=12`; `env` wins when both set the same variable.
`${workspaceFolder}` is the directory that contains `.vscode`. For Rust, `cargo` says how to build the
program; `"program"` with a path starts one that is already built.

### Traps

- **Reload modes.** `uvicorn --reload` works, and the debugger follows every reload. With
  `tsx watch --inspect` and `node --watch --inspect` a reload ends the session: attach again with
  `<leader>dA`. Started from `launch.json`, all three keep working across reloads: add
  `--reload` to `args`, `"runtimeArgs": ["watch"]` for tsx or `"runtimeArgs": ["--watch"]` for node. Go
  and Rust have no reload mode of their own; after a rebuild it is a new process, so attach again.
- **`go run`.** Its programs carry no debug information. Attaching works, but the breakpoint stays `x` and
  never stops. Use one of the Go commands above.
- **`cargo run --release`.** The same: a release build carries no debug information, so the breakpoint stays `x`.
- **Rust lines that stop twice.** A line with a macro such as `assert_eq!` or `println!` consists of
  several steps, and a breakpoint can stop at more than one of them. Press `<leader>dc` again.
- **Rust `.await`.** `<leader>dsi` needs a few presses to get into an `async` function. A breakpoint in it is
  quicker.
- **Timeouts.** A client or proxy that waits 30 seconds gives up while you are still reading. The server
  is fine: `<leader>dc` lets it finish, and the next request works. Raise the timeout where you can, for
  example `curl --max-time 600`.
- **The whole server is paused**, not only your request. Everything else it serves waits too, including
  health checks, so do not do this to a server other people use.
- **Several requests at one breakpoint.** Look at a value such as the order number to know which one you
  are in. In Python a step can end up in the other request. In Go, one that arrives at the same moment
  can pass without a stop of its own.
- **Only one specific request.** Use `<leader>dB` and a condition in the language of the program:
  `order.item == "lamp"` in Python and Rust, `body.Item == "lamp"` in Go, `order.item === "lamp"` in
  TypeScript and JavaScript. All other requests pass. In Rust, conditions and values cannot call methods,
  and a condition on a name that starts with `not` needs `/nat` in front, as in `/nat notes == 2`;
  without it, every request stops.

## Icons and colours

Plain text is the default, so any font works. With a Nerd Font in the terminal:

```sh
~/.nvim/install.sh icons on
```

A macOS Terminal.app too old for 24-bit colour gets a simpler built-in colour scheme.

## Pinned versions

| What | Where |
| --- | --- |
| Neovim, ripgrep, Node, tree-sitter, js-debug, debugpy, rust-analyzer, CodeLLDB | `scripts/versions.sh`, downloads verified by SHA-256 |
| gopls, Delve and the Go that compiles them | `scripts/versions.sh`, verified by Go's checksum database |
| Plugins | `lazy-lock.json` |
| Syntax parsers | fixed by the nvim-treesitter commit in `lazy-lock.json` |
| TypeScript and Python servers, tsx | `servers/package-lock.json` |

Using the configuration with another Neovim needs version 0.12 or newer; older ones show a message
and start without it.

`tests/run.sh` installs the committed state into a throwaway home directory and tests it there,
with and without a network.

## VS Code fallback

| Task | macOS | Linux |
| --- | --- | --- |
| Find a file | `Cmd+P` | `Ctrl+P` |
| Search text in the project | `Cmd+Shift+F` | `Ctrl+Shift+F` |
| Symbol in the project | `Cmd+T` | `Ctrl+T` |
| Symbol in this file | `Cmd+Shift+O` | `Ctrl+Shift+O` |
| Go to definition | `F12` | `F12` |
| Definition to the side | `Cmd+K F12` | `Ctrl+K F12` |
| References | `Shift+F12` | `Shift+F12` |
| Implementations | `Cmd+F12` | `Ctrl+F12` |
| Back / forward | `Ctrl+-` / `Ctrl+Shift+-` | `Ctrl+Alt+-` / `Ctrl+Shift+-` |
| Next problem | `F8` | `F8` |
| File tree | `Cmd+Shift+E` | `Ctrl+Shift+E` |
| Breakpoint | `F9` | `F9` |
| Start or continue debugging | `F5` | `F5` |
| Step over / into / out | `F10` / `F11` / `Shift+F11` | `F10` / `F11` / `Shift+F11` |

## Licence

[MIT](LICENSE)
