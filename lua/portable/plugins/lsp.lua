local function on_attach(ev)
  local function map(modes, lhs, rhs, desc)
    vim.keymap.set(modes, lhs, rhs, { buffer = ev.buf, silent = true, desc = desc })
  end

  local function definition_in(split)
    return function()
      vim.cmd(split)
      vim.cmd("Telescope lsp_definitions")
    end
  end

  map("n", "gR", "<cmd>Telescope lsp_references<CR>", "Show references")
  map("n", "gD", "<cmd>Telescope lsp_definitions<CR>", "Go to definition")
  map("n", "gd", definition_in("vsplit"), "Open definition in vertical split")
  map("n", "ghd", definition_in("split"), "Open definition in horizontal split")
  map("n", "gi", "<cmd>Telescope lsp_implementations<CR>", "Go to implementations")
  map("n", "gt", "<cmd>Telescope lsp_type_definitions<CR>", "Go to type definition")
  map("n", "K", vim.lsp.buf.hover, "Show documentation under cursor")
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
        local python = (config.root_dir or vim.fn.getcwd()) .. "/.venv/bin/python"
        if not vim.env.VIRTUAL_ENV and vim.fn.executable(python) == 1 then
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

    if vim.fn.executable(paths.node) == 1 then
      vim.lsp.enable({ "ts_ls", "pyright" })
    end
    if vim.fn.executable(paths.gopls) == 1 then
      if vim.fn.executable("go") == 1 then
        vim.lsp.enable("gopls")
      else
        vim.api.nvim_create_autocmd("FileType", {
          pattern = "go",
          once = true,
          callback = function()
            vim.notify("Go navigation is off: the 'go' command is not in PATH", vim.log.levels.WARN)
          end,
        })
      end
    end
  end,
}
