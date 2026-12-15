# nvim-portable

A small, pinned Neovim setup for reading, navigating and debugging code: fuzzy search, symbols,
definitions, references and a debugger for TypeScript, JavaScript, Go and Python, plus syntax
highlighting for those and SQL, JSON, YAML, Bash, Markdown, Lua, Dockerfile, HTML and CSS.

It lives next to an existing Neovim setup and never touches it.

## Install

```sh
git clone <this repository> ~/nvim-portable
~/nvim-portable/install.sh
```

Then run `nvp` instead of `nvim`. Keep the clone: the configuration is used straight from it.

The installer says what it is going to do and asks first (`--yes` skips the question). Running it
again is safe: it only does what is missing, and puts back anything that moved off its pin.

What has to be on the machine:

- **git, make and a C compiler.** On macOS these are Apple's Command Line Tools; the installer
  offers to open their installer.
- **Go 1.21 or newer**, for Go projects only. On macOS the installer offers `brew install go`.
  `--without-go` skips Go support.
- **[uv](https://docs.astral.sh/uv/)**, for debugging Python projects only.

Everything else is downloaded as a private, pinned copy into `~/.local/share/nvim-portable`
(about 500 MB), including Neovim itself. After that, nothing is downloaded or updated at startup,
and it works without a network.

macOS on Apple silicon is tested. Intel Macs and Linux (glibc) use the same script but are untested.

## Check

```sh
~/nvim-portable/install.sh check
```

Prints PASS or FAIL for every tool, plugin pin, language, language server and debugger. It opens small
sample projects, really jumps between their files and really stops at a breakpoint.

## Uninstall

```sh
~/nvim-portable/install.sh uninstall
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
with a spinner while it is still loading, and a tick once it is ready.

Text search takes regular expressions, so a literal `(` is typed as `\(`.

No key needs Option/Alt.

## Debugging

The keys are the same in every language.

| Key | What it does |
| --- | --- |
| `<leader>db` / `<leader>dB` | Breakpoint / breakpoint with a condition |
| `<leader>dr` | Debug this file (Go: this package main) |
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
| TypeScript | tsx, or the compiled file through its source map (`<leader>dc`) | vitest, jest | a process or a port |
| JavaScript | node | vitest, jest | a process or a port |

Nothing is added to the project. Programs that wait for a debugger are started like this:

```sh
uv run python ~/.local/share/nvim-portable/tools/debugpy/src/debugpy --listen 5678 app.py
```

```sh
~/.local/share/nvim-portable/tools/delve/dlv debug --headless --accept-multiclient --continue --listen 127.0.0.1:2345 .
```

```sh
node --inspect server.js
```

Limits: Python needs 3.10 or newer, and a Python program can only be attached to when it was started as
above. `preLaunchTask` in `launch.json` is ignored.

On macOS, Go debugging asks for your password the first time, and again some hours later, unless
Developer Mode is on. An administrator can turn it on with:

```sh
sudo DevToolsSecurity -enable
```

## Icons and colours

Plain text is the default, so any font works. With a Nerd Font in the terminal:

```sh
~/nvim-portable/install.sh icons on
```

A macOS Terminal.app too old for 24-bit colour gets a simpler built-in colour scheme.

## Pinned versions

| What | Where |
| --- | --- |
| Neovim, ripgrep, Node, tree-sitter, js-debug, debugpy | `scripts/versions.sh`, downloads verified by SHA-256 |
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
