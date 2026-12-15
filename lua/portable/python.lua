local M = {}

--- The interpreter of the project a file belongs to: the nearest .venv above it, as uv creates it,
--- or an activated environment. Looked up every time, so a .venv made later is found too.
function M.find(path)
  local venv = vim.fs.find(function(name, dir)
    return name == ".venv" and vim.fn.executable(dir .. "/.venv/bin/python") == 1
  end, { path = path, upward = true, limit = 1 })[1]
  venv = venv or vim.env.VIRTUAL_ENV
  local python = venv and venv .. "/bin/python"
  return python and vim.fn.executable(python) == 1 and python or nil
end

return M
