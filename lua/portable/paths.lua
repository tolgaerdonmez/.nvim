-- Everything install.sh downloads lives under this one directory.
local tools = vim.fn.stdpath("data") .. "/tools"

return {
  tools = tools,
  bin = tools .. "/bin",
  fallback = tools .. "/fallback",
  node = tools .. "/node/bin/node",
  servers = tools .. "/servers/node_modules",
  gopls = tools .. "/gopls/gopls",
  delve = tools .. "/delve/dlv",
  rust_analyzer = tools .. "/rust-analyzer/rust-analyzer",
  codelldb = tools .. "/codelldb/adapter/codelldb",
  debugpy = tools .. "/debugpy/src/debugpy",
  js_debug = tools .. "/js-debug/src/dapDebugServer.js",
}
