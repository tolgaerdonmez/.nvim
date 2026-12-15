local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"

-- Only install.sh downloads things. A normal start never touches the network.
local installing = vim.env.NVIM_PORTABLE_INSTALL == "plugins"

if not vim.uv.fs_stat(lazypath) then
  vim.api.nvim_echo({ { "nvim-portable: plugins are missing. Run ./install.sh first.", "ErrorMsg" } }, true, {})
  return
end
vim.opt.rtp:prepend(lazypath)

require("lazy").setup({ { import = "portable.plugins" } }, {
  -- install.sh points this at a temporary copy, so an interrupted install can never rewrite the pins.
  lockfile = vim.env.NVIM_PORTABLE_LOCKFILE or vim.fn.stdpath("config") .. "/lazy-lock.json",
  install = { missing = installing },
  checker = { enabled = false },
  change_detection = { enabled = false },
  rocks = { enabled = false },
  pkg = { enabled = false },
  ui = {
    icons = require("portable.icons").plain({
      cmd = "cmd ",
      config = "conf ",
      debug = "debug ",
      event = "event ",
      favorite = "* ",
      ft = "ft ",
      init = "init ",
      import = "import ",
      keys = "keys ",
      lazy = "lazy ",
      loaded = "●",
      not_loaded = "○",
      plugin = "plugin ",
      runtime = "runtime ",
      require = "require ",
      source = "source ",
      start = "start ",
      task = "✓ ",
      list = { "●", "➜", "★", "‒" },
    }),
  },
})
