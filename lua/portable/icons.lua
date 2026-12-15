-- Icons need a Nerd Font, so plain text is the default.
-- Switch with `./install.sh icons on|off`, or NVIM_PORTABLE_ICONS=1|0 for one run.
local env = vim.env.NVIM_PORTABLE_ICONS
local enabled
if env and env ~= "" then
  enabled = env == "1"
else
  enabled = vim.uv.fs_stat(vim.fn.stdpath("data") .. "/icons-on") ~= nil
end

local M = { enabled = enabled }

--- Overrides for plugins whose defaults are Nerd Font glyphs; nil keeps the default.
function M.plain(value)
  return not enabled and value or nil
end

return M
