local icons = require("portable.icons")

local no_kind_icons = {}
for name in pairs(vim.lsp.protocol.SymbolKind) do
  if type(name) == "string" then
    no_kind_icons[name] = ""
  end
end

local key_names = {}
for name in ("Up Down Left Right C M D S CR Esc NL BS Space Tab ScrollWheelDown ScrollWheelUp"):gmatch("%S+") do
  key_names[name] = name .. " "
end
for n = 1, 12 do
  key_names["F" .. n] = "F" .. n
end

return {
  {
    "tiagovla/tokyodark.nvim",
    lazy = false,
    priority = 1000,
    config = function()
      -- tokyodark only defines 24-bit colours, so 256-colour terminals get a built-in scheme.
      vim.cmd.colorscheme(vim.o.termguicolors and "tokyodark" or "habamax")
    end,
  },
  {
    "nvim-lualine/lualine.nvim",
    lazy = false,
    config = function()
      local plain = icons.plain({ left = "", right = "" })
      require("lualine").setup({
        options = {
          icons_enabled = icons.enabled,
          section_separators = plain,
          component_separators = icons.plain({ left = "|", right = "|" }),
        },
        sections = {
          lualine_a = { "mode" },
          lualine_b = { { "filename", path = 1 }, "diagnostics" },
          lualine_c = { "branch", "diff" },
          -- Server name, a spinner while it is still indexing, then a tick.
          lualine_x = { "lsp_status", "encoding", "fileformat", "filetype" },
        },
      })
    end,
  },
  {
    "nvim-tree/nvim-tree.lua",
    lazy = false,
    config = function()
      require("nvim-tree").setup({
        view = { relativenumber = false, adaptive_size = true, side = "left" },
        renderer = {
          indent_markers = { enable = true },
          icons = icons.plain({
            show = { file = false },
            glyphs = {
              symlink = "@",
              bookmark = "*",
              hidden = ".",
              folder = {
                arrow_closed = ">",
                arrow_open = "v",
                default = "",
                open = "",
                empty = "",
                empty_open = "",
                symlink = "@",
                symlink_open = "@",
              },
              git = { unmerged = "!", deleted = "-" },
            },
          }),
        },
        -- Open files in the current split instead of asking which one.
        actions = { open_file = { window_picker = { enable = false } } },
        filters = { dotfiles = true, custom = { ".DS_Store" } },
        git = { ignore = true },
      })

      local function map(lhs, command, desc)
        vim.keymap.set("n", lhs, "<cmd>" .. command .. "<CR>", { desc = desc })
      end
      map("<leader>ee", "NvimTreeToggle", "Toggle file explorer")
      map("<leader>ef", "NvimTreeFindFile", "Show the current file in file explorer")
      map("<leader>ec", "NvimTreeCollapse", "Collapse file explorer")
      map("<leader>er", "NvimTreeRefresh", "Refresh file explorer")
    end,
  },
  {
    "folke/trouble.nvim",
    cmd = "Trouble",
    opts = {
      -- The default warning is long enough to stop at a "Press ENTER" prompt.
      warn_no_results = false,
      open_no_results = true,
      icons = icons.plain({
        indent = { fold_open = "v ", fold_closed = "> " },
        folder_closed = "",
        folder_open = "",
        kinds = no_kind_icons,
      }),
    },
    keys = {
      { "<leader>xx", "<cmd>Trouble diagnostics toggle<cr>", desc = "Diagnostics" },
      { "<leader>xX", "<cmd>Trouble diagnostics toggle filter.buf=0<cr>", desc = "Buffer diagnostics" },
      {
        "<leader>xe",
        "<cmd>Trouble diagnostics toggle filter.severity=vim.diagnostic.severity.ERROR<cr>",
        desc = "Errors",
      },
      {
        "<leader>xE",
        "<cmd>Trouble diagnostics toggle filter.buf=0 filter.severity=vim.diagnostic.severity.ERROR<cr>",
        desc = "Buffer errors",
      },
      { "<leader>cs", "<cmd>Trouble symbols toggle focus=false<cr>", desc = "Symbol outline" },
      {
        "<leader>cl",
        "<cmd>Trouble lsp toggle focus=false win.position=right<cr>",
        desc = "Definitions/references side list",
      },
      { "<leader>xL", "<cmd>Trouble loclist toggle<cr>", desc = "Location list" },
      { "<leader>xQ", "<cmd>Trouble qflist toggle<cr>", desc = "Quickfix list" },
    },
  },
  {
    -- Choices and questions in a window; long lists can be searched.
    "stevearc/dressing.nvim",
    event = "VeryLazy",
    opts = { select = { backend = { "telescope", "builtin" } } },
  },
  {
    "folke/which-key.nvim",
    event = "VeryLazy",
    init = function()
      vim.o.timeout = true
      vim.o.timeoutlen = 500
    end,
    opts = {
      icons = icons.plain({
        mappings = false,
        keys = key_names,
      }),
      spec = {
        { "<leader>c", group = "code" },
        { "<leader>d", group = "debug" },
        { "<leader>dp", group = "test" },
        { "<leader>ds", group = "step" },
        { "<leader>e", group = "explorer" },
        { "<leader>f", group = "find" },
        { "<leader>h", group = "git hunks" },
        { "<leader>m", group = "format" },
        { "<leader>n", group = "swap next / no highlight" },
        { "<leader>p", group = "swap previous" },
        { "<leader>r", group = "rename / restart" },
        { "<leader>s", group = "splits" },
        { "<leader>t", group = "tabs" },
        { "<leader>x", group = "lists" },
      },
    },
  },
}
