return {
  "nvim-telescope/telescope.nvim",
  dependencies = {
    "nvim-lua/plenary.nvim",
    { "nvim-telescope/telescope-fzf-native.nvim", build = "make" },
    { "nvim-tree/nvim-web-devicons", cond = require("portable.icons").enabled },
    "folke/trouble.nvim",
  },
  config = function()
    local telescope = require("telescope")
    local actions = require("telescope.actions")

    local to_trouble = require("telescope.actions.mt").transform_mod({
      open = function()
        require("trouble").open("qflist")
      end,
    })

    local wide = { show_line = false, fname_width = 80 }

    telescope.setup({
      defaults = {
        path_display = { "truncate" },
        layout_config = { horizontal = { preview_width = 0.55 } },
        mappings = {
          i = {
            ["<C-k>"] = actions.move_selection_previous,
            ["<C-j>"] = actions.move_selection_next,
            -- Sends the <Tab>-selected entries, or everything when nothing is selected.
            -- Telescope puts "everything" on <M-q>, which a Mac keyboard cannot type by default.
            ["<C-q>"] = actions.smart_send_to_qflist + to_trouble.open,
            ["<C-t>"] = function(...)
              require("trouble.sources.telescope").open(...)
            end,
          },
        },
      },
      pickers = {
        lsp_references = wide,
        lsp_definitions = wide,
        lsp_implementations = wide,
        lsp_type_definitions = wide,
        -- Wider than the rest, so the file and the symbol name both fit.
        lsp_dynamic_workspace_symbols = {
          -- p/v/src/node/server/index.ts: the end of a path says more than its start.
          path_display = { shorten = { len = 1, exclude = { -2, -1 } } },
          fname_width = 32,
          symbol_width = 28,
          layout_config = { horizontal = { width = 0.95, preview_width = 0.45 } },
        },
      },
    })

    telescope.load_extension("fzf")

    local function map(lhs, picker, desc)
      vim.keymap.set("n", lhs, "<cmd>Telescope " .. picker .. "<cr>", { desc = desc })
    end

    map("<leader>ff", "find_files", "Find files")
    map("<leader>fr", "oldfiles", "Find recent files")
    map("<leader>fs", "live_grep", "Search text in project")
    map("<leader>fc", "grep_string", "Search word under cursor in project")
    map("<leader>fo", "lsp_document_symbols", "Symbols in this file")
    map("<leader>fm", "lsp_document_symbols symbols=function,method,class", "Functions/methods/classes in this file")
    map("<leader>fS", "lsp_dynamic_workspace_symbols", "Symbols in the whole project")
  end,
}
