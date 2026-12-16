local icons = require("portable.icons")

local function call(module, fn, ...)
  local args = { ... }
  return function()
    require(module)[fn](unpack(args))
  end
end

local function condition()
  vim.ui.input({ prompt = "Stop when: " }, function(answer)
    if answer and answer ~= "" then
      require("dap").set_breakpoint(answer)
    end
  end)
end

local function key(lhs, rhs, desc, mode)
  return { lhs, rhs, desc = desc, mode = mode or "n" }
end

return {
  "mfussenegger/nvim-dap",
  dependencies = {
    { "rcarriga/nvim-dap-ui", dependencies = { "nvim-neotest/nvim-nio" } },
    -- At the end of the line, where values cannot be mistaken for code.
    { "theHamsta/nvim-dap-virtual-text", opts = { virt_text_pos = "eol" } },
    "leoluz/nvim-dap-go",
  },
  keys = {
    key("<leader>db", call("dap", "toggle_breakpoint"), "Toggle breakpoint"),
    key("<leader>dB", condition, "Conditional breakpoint"),
    key("<leader>dr", call("portable.debug", "file"), "Debug this file / package main / binary"),
    key("<leader>dpr", call("portable.debug", "test"), "Debug test under cursor"),
    key("<leader>dA", call("portable.debug", "attach"), "Attach to running program"),
    key("<leader>da", call("portable.debug", "pick_launch_json"), "Run from launch.json"),
    key("<leader>dc", call("dap", "continue"), "Continue / choose what to start"),
    key("<leader>dso", call("dap", "step_over"), "Step over"),
    key("<leader>dsi", call("dap", "step_into"), "Step into"),
    key("<leader>dsu", call("dap", "step_out"), "Step out (up)"),
    key("<leader>dg", call("dap", "run_to_cursor"), "Run to cursor"),
    key("<leader>de", call("dapui", "eval"), "Evaluate under cursor / selection", { "n", "x" }),
    key("<leader>dR", call("portable.debug", "restart"), "Restart"),
    key("<leader>dq", call("portable.debug", "stop"), "Stop debugging"),
    key("<leader>du", call("dapui", "toggle"), "Toggle debugger panels"),
    key("<F5>", call("dap", "continue"), "Continue"),
    key("<F10>", call("dap", "step_over"), "Step over"),
    key("<F11>", call("dap", "step_into"), "Step into"),
  },
  config = function()
    for name, sign in pairs({
      DapBreakpoint = { "B", "DiagnosticError" },
      DapBreakpointCondition = { "C", "DiagnosticError" },
      DapBreakpointRejected = { "x", "DiagnosticWarn" },
      DapLogPoint = { "L", "DiagnosticInfo" },
      DapStopped = { ">", "DiagnosticOk", "CursorLine" },
    }) do
      vim.fn.sign_define(name, { text = sign[1], texthl = sign[2], linehl = sign[3] or "" })
    end

    require("dapui").setup({
      icons = icons.plain({ expanded = "v", collapsed = ">", current_frame = ">" }),
      -- The buttons are Nerd Font glyphs.
      controls = { enabled = icons.enabled },
      layouts = {
        {
          position = "left",
          size = 45,
          elements = {
            { id = "scopes", size = 0.5 },
            { id = "stacks", size = 0.2 },
            { id = "watches", size = 0.15 },
            { id = "breakpoints", size = 0.15 },
          },
        },
        { position = "bottom", size = 10, elements = { "repl" } },
      },
    })
    require("portable.debug").setup()
  end,
}
