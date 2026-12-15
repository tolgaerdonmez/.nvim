local opt = vim.opt
local paths = require("portable.paths")

-- The pinned ripgrep comes first; the last entry only helps when `go` is not in PATH.
vim.env.PATH = paths.bin .. ":" .. vim.env.PATH .. ":" .. paths.fallback

-- nvim-tree replaces netrw.
vim.g.loaded_netrw = 1
vim.g.loaded_netrwPlugin = 1

-- No remote plugins are used; skipping the providers saves startup time.
for _, provider in ipairs({ "node", "perl", "python3", "ruby" }) do
  vim.g["loaded_" .. provider .. "_provider"] = 0
end

-- These ftplugins define buffer-local ]m, [[ and similar, which would hide ours.
vim.g.no_python_maps = 1
vim.g.no_go_maps = 1
vim.g.omni_sql_no_default_maps = 1

opt.relativenumber = true
opt.number = true

opt.tabstop = 2
opt.shiftwidth = 2
opt.expandtab = true
opt.autoindent = true

opt.wrap = false

opt.ignorecase = true
opt.smartcase = true

opt.cursorline = true
opt.background = "dark"
opt.signcolumn = "yes"

-- Older versions of macOS Terminal.app cannot draw 24-bit colour and show garbage if forced.
local colorterm = vim.env.COLORTERM or ""
opt.termguicolors = vim.env.TERM_PROGRAM ~= "Apple_Terminal" or colorterm == "truecolor" or colorterm == "24bit"

opt.backspace = "indent,eol,start"
opt.clipboard:append("unnamedplus")

opt.splitright = true
opt.splitbelow = true

opt.swapfile = false

vim.filetype.add({ extension = { mdc = "markdown" } })

local severity = vim.diagnostic.severity
local icons = require("portable.icons").enabled
vim.diagnostic.config({
  signs = {
    text = {
      [severity.ERROR] = icons and " " or "E",
      [severity.WARN] = icons and " " or "W",
      [severity.HINT] = icons and "󰠠 " or "H",
      [severity.INFO] = icons and " " or "I",
    },
  },
})
