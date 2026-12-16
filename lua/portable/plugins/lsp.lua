-- While rust-analyzer loads a project it answers "nothing found", where the other servers wait.
-- So its keys wait instead: the last one pressed runs when it is ready, if the cursor is still there.
local rust = { loading = {}, waiting = {} }

function rust.status(_, status, ctx)
  rust.loading[ctx.client_id] = not status.quiescent
  if not status.quiescent then
    return
  end
  if status.health ~= "ok" and status.message then
    local message = status.message
    if message:find("rust-src", 1, true) then
      message = "the toolchain has no standard library sources. Run 'rustup component add rust-src'"
    end
    vim.notify_once("Rust: " .. message, vim.log.levels.WARN)
  end
  local action = rust.waiting[ctx.client_id]
  if action then
    rust.waiting[ctx.client_id] = nil
    vim.api.nvim_echo({ { "" } }, false, {})
    action()
  end
end

local function when_loaded(action)
  return function()
    local client = vim.lsp.get_clients({ bufnr = 0, name = "rust_analyzer" })[1]
    if not client or rust.loading[client.id] == false then
      return action()
    end
    local function place()
      return vim.api.nvim_get_current_win() .. " " .. table.concat(vim.fn.getpos("."), " ") .. vim.fn.bufnr()
    end
    local pressed = place()
    vim.api.nvim_echo({ { "Waiting for rust-analyzer to load the project" } }, false, {})
    rust.waiting[client.id] = function()
      if place() == pressed then
        action()
      end
    end
  end
end

local function on_attach(ev)
  local function map(modes, lhs, rhs, desc)
    vim.keymap.set(modes, lhs, rhs, { buffer = ev.buf, silent = true, desc = desc })
  end

  local function find(what, split)
    return when_loaded(function()
      if split then
        vim.cmd(split)
      end
      vim.cmd("Telescope lsp_" .. what)
    end)
  end

  map("n", "gR", find("references"), "Show references")
  map("n", "gD", find("definitions"), "Go to definition")
  map("n", "gd", find("definitions", "vsplit"), "Open definition in vertical split")
  map("n", "ghd", find("definitions", "split"), "Open definition in horizontal split")
  map("n", "gi", find("implementations"), "Go to implementations")
  map("n", "gt", find("type_definitions"), "Go to type definition")
  map("n", "K", when_loaded(vim.lsp.buf.hover), "Show documentation under cursor")
  map({ "n", "v" }, "<leader>ca", vim.lsp.buf.code_action, "See code actions")
  map("n", "<leader>rn", vim.lsp.buf.rename, "Rename symbol")
  map({ "n", "v" }, "<leader>mp", vim.lsp.buf.format, "Format file or selection")
  map("n", "<leader>rs", "<cmd>lsp restart<CR>", "Restart language servers")
end

return {
  "neovim/nvim-lspconfig",
  lazy = false,
  dependencies = { "hrsh7th/cmp-nvim-lsp" },
  config = function()
    local paths = require("portable.paths")

    vim.api.nvim_create_autocmd("LspAttach", {
      group = vim.api.nvim_create_augroup("portable_lsp", {}),
      callback = on_attach,
    })

    -- The servers run on their own pinned Node, so a project's .nvmrc or Volta pin cannot break them.
    vim.lsp.config("*", { capabilities = require("cmp_nvim_lsp").default_capabilities() })

    vim.lsp.config("ts_ls", {
      cmd = { paths.node, paths.servers .. "/typescript-language-server/lib/cli.mjs", "--stdio" },
      init_options = {
        hostInfo = "neovim",
        -- Otherwise tsserver runs `npm install @types/...` in the background.
        disableAutomaticTypingAcquisition = true,
        tsserver = {
          -- Used when the project has no usable TypeScript of its own.
          fallbackPath = paths.servers .. "/typescript/lib/tsserver.js",
          -- The quick syntax-only server answers while the project still loads, and then
          -- "go to definition" stops at the import line. Waiting gives the right place.
          useSyntaxServer = "never",
        },
      },
      before_init = function(params, config)
        -- TypeScript 7 no longer ships tsserver. Naming ours up front avoids a warning on every start.
        local theirs = (config.root_dir or vim.fn.getcwd()) .. "/node_modules/typescript"
        if vim.uv.fs_stat(theirs) and not vim.uv.fs_stat(theirs .. "/lib/tsserver.js") then
          params.initializationOptions.tsserver.path = paths.servers .. "/typescript/lib/tsserver.js"
        end
      end,
    })

    vim.lsp.config("pyright", {
      cmd = { paths.node, paths.servers .. "/pyright/langserver.index.js", "--stdio" },
      before_init = function(_, config)
        local python = require("portable.python").find(config.root_dir or vim.fn.getcwd())
        if python then
          config.settings.python.pythonPath = python
        end
      end,
    })

    vim.lsp.config("gopls", {
      cmd = { paths.gopls },
      settings = {
        -- The default also searches every dependency and the standard library.
        gopls = { symbolScope = "workspace" },
      },
    })

    local rust_root = vim.lsp.config.rust_analyzer.root_dir
    vim.lsp.config("rust_analyzer", {
      cmd = { paths.rust_analyzer },
      -- The standard library belongs to the project it was opened from, wherever the toolchain is.
      root_dir = function(bufnr, on_dir)
        if not vim.api.nvim_buf_get_name(bufnr):find("/rustlib/src/", 1, true) then
          return rust_root(bufnr, on_dir)
        end
        local client = vim.lsp.get_clients({ name = "rust_analyzer" })[1]
        if client then
          on_dir(client.root_dir)
        end
      end,
      handlers = { ["experimental/serverStatus"] = rust.status },
      settings = {
        ["rust-analyzer"] = {
          -- A directory of its own. Otherwise the debugger's builds wait for its checks.
          cargo = { targetDir = true },
          -- The default only finds types, not functions.
          workspace = { symbol = { search = { kind = "all_symbols" } } },
        },
      },
    })

    if vim.fn.executable(paths.node) == 1 then
      vim.lsp.enable({ "ts_ls", "pyright" })
    end

    -- These two run the language's own tools. Without them, say so once and leave the server off.
    local function enable(server, path, filetype, tools)
      if vim.fn.executable(path) == 0 then
        return
      end
      for _, tool in ipairs(tools) do
        if vim.fn.executable(tool) == 0 then
          vim.api.nvim_create_autocmd("FileType", {
            pattern = filetype,
            once = true,
            callback = function()
              local message = "%s navigation is off: the '%s' command is not in PATH"
              vim.notify(message:format(filetype:gsub("^%l", string.upper), tool), vim.log.levels.WARN)
            end,
          })
          return
        end
      end
      vim.lsp.enable(server)
    end
    enable("gopls", paths.gopls, "go", { "go" })
    enable("rust_analyzer", paths.rust_analyzer, "rust", { "cargo", "rustc" })
  end,
}
