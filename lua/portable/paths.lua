-- Everything install.sh downloads lives under this one directory.
local tools = vim.fn.stdpath("data") .. "/tools"

return {
  tools = tools,
  bin = tools .. "/bin",
  fallback = tools .. "/fallback",
  node = tools .. "/node/bin/node",
  servers = tools .. "/servers/node_modules",
  gopls = tools .. "/gopls/gopls",
}
