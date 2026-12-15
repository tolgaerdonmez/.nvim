-- A message longer than one line stops Neovim at a "Press ENTER" prompt. Cut it to one line on
-- screen; `:messages` still has all of it.
local notify = vim.notify

vim.notify = function(message, level, opts)
  local line = tostring(message):gsub("%s*\n%s*", " ")
  return notify(line, level, vim.tbl_extend("force", opts or {}, { _truncate = true }))
end
