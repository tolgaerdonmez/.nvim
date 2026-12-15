vim.g.mapleader = " "

local map = vim.keymap.set

map("i", "jk", "<ESC>", { desc = "Exit insert mode with jk" })
map("n", "<leader>nh", "<cmd>nohl<CR>", { desc = "Clear search highlights" })

map("n", "<leader>+", "<C-a>", { desc = "Increment number" })
map("n", "<leader>-", "<C-x>", { desc = "Decrement number" })

-- tabs
map("n", "<leader>to", "<cmd>tabnew<CR>", { desc = "Open new tab" })
map("n", "<leader>tx", "<cmd>tabclose<CR>", { desc = "Close current tab" })
map("n", "<leader>tn", "<cmd>tabn<CR>", { desc = "Go to next tab" })
map("n", "<leader>tp", "<cmd>tabp<CR>", { desc = "Go to previous tab" })
map("n", "<leader>tf", "<cmd>tabnew %<CR>", { desc = "Open current buffer in new tab" })

map("x", "<Tab>", ">", { desc = "Indent selection forth" })
map("x", "<S-Tab>", "<", { desc = "Indent selection back" })

-- splits
map("n", "<leader>sv", "<C-w>v", { desc = "Split window vertically" })
map("n", "<leader>sh", "<C-w>s", { desc = "Split window horizontally" })
map("n", "<leader>se", "<C-w>=", { desc = "Make splits equal size" })
map("n", "<leader>sx", "<cmd>close<CR>", { desc = "Close current split" })
map("n", "<leader>sm", function()
  if vim.t.maximized then
    vim.cmd("wincmd =")
  else
    vim.cmd("wincmd _ | wincmd |")
  end
  vim.t.maximized = not vim.t.maximized
end, { desc = "Maximize/minimize a split" })

map("n", "<C-h>", "<C-w>h", { desc = "Go to left split" })
map("n", "<C-j>", "<C-w>j", { desc = "Go to lower split" })
map("n", "<C-k>", "<C-w>k", { desc = "Go to upper split" })
map("n", "<C-l>", "<C-w>l", { desc = "Go to right split" })

map("n", "<C-W>h", "10<C-W><", { silent = true, desc = "Decrease window width" })
map("n", "<C-W>l", "10<C-W>>", { silent = true, desc = "Increase window width" })
map("n", "<C-W>j", "10<C-W>-", { silent = true, desc = "Decrease window height" })
map("n", "<C-W>k", "10<C-W>+", { silent = true, desc = "Increase window height" })

map("n", "<leader><leader>", "<cmd>set wrap!<CR>", { desc = "Toggle line wrapping" })
map("n", "gF", "<C-w>vgF", { desc = "Follow file under cursor in vertical split" })

-- diagnostics
local function jump(count)
  return function()
    vim.diagnostic.jump({
      count = count,
      on_jump = function(_, bufnr)
        vim.diagnostic.open_float({ bufnr = bufnr, scope = "cursor", focus = false })
      end,
    })
  end
end
map("n", "[d", jump(-1), { desc = "Go to previous diagnostic" })
map("n", "]d", jump(1), { desc = "Go to next diagnostic" })
-- <leader>d is also the start of the debugger keys, so it waits for 'timeoutlen' first.
map("n", "<leader>d", vim.diagnostic.open_float, { desc = "Show line diagnostics" })
map("n", "<leader>dd", vim.diagnostic.open_float, { desc = "Show line diagnostics, without the wait" })
map("n", "<leader>D", "<cmd>Telescope diagnostics bufnr=0<CR>", { desc = "Show buffer diagnostics" })

-- Nothing formats on save here; :W stays because the fingers know it.
vim.api.nvim_create_user_command("W", "noautocmd w", { desc = "Save without autocommands" })
