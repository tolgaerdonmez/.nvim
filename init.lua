-- nvim-portable: a small, pinned Neovim setup for reading and navigating code.
-- The minimum version comes from nvim-treesitter's main branch, which needs 0.12.
if vim.fn.has("nvim-0.12") == 0 then
  local v = vim.version()
  vim.api.nvim_echo({
    {
      ("nvim-portable needs Neovim 0.12 or newer, but this is %d.%d.%d. "):format(v.major, v.minor, v.patch)
        .. "Run ./install.sh and start it with 'nvp', which uses its own pinned Neovim.",
      "ErrorMsg",
    },
  }, true, {})
  return
end

require("portable.options")
require("portable.keymaps")
require("portable.notify")
require("portable.lazy")
