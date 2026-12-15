local function textobjects()
  require("nvim-treesitter-textobjects").setup({
    select = { lookahead = true },
    move = { set_jumps = true },
  })

  local map = vim.keymap.set
  local select = require("nvim-treesitter-textobjects.select")
  local move = require("nvim-treesitter-textobjects.move")
  local swap = require("nvim-treesitter-textobjects.swap")

  local function object(modes, lhs, query, desc)
    map(modes, lhs, function()
      select.select_textobject(query, "textobjects")
    end, { desc = "Select " .. desc })
  end

  local both = { "x", "o" }
  object(both, "a=", "@assignment.outer", "outer part of an assignment")
  object(both, "i=", "@assignment.inner", "inner part of an assignment")
  object(both, "a:", "@property.outer", "outer part of an object property")
  object(both, "i:", "@property.inner", "inner part of an object property")
  object(both, "aa", "@parameter.outer", "outer part of a parameter/argument")
  object(both, "ia", "@parameter.inner", "inner part of a parameter/argument")
  object(both, "ai", "@conditional.outer", "outer part of a conditional")
  object(both, "ii", "@conditional.inner", "inner part of a conditional")
  object(both, "al", "@loop.outer", "outer part of a loop")
  object(both, "il", "@loop.inner", "inner part of a loop")
  object(both, "af", "@call.outer", "outer part of a function call")
  object(both, "if", "@call.inner", "inner part of a function call")
  object(both, "am", "@function.outer", "outer part of a method/function definition")
  object(both, "im", "@function.inner", "inner part of a method/function definition")
  object(both, "ac", "@class.outer", "outer part of a class")
  object(both, "ic", "@class.inner", "inner part of a class")
  -- Operator-pending only: in visual mode these would make plain `l` and `r` wait for a second key.
  object("o", "l=", "@assignment.lhs", "left hand side of an assignment")
  object("o", "r=", "@assignment.rhs", "right hand side of an assignment")
  object("o", "l:", "@property.lhs", "left part of an object property")
  object("o", "r:", "@property.rhs", "right part of an object property")

  local function motion(lhs, fn, query, group, desc)
    map({ "n", "x", "o" }, lhs, function()
      -- Keep the built-in ]c / [c while looking at a diff.
      if vim.wo.diff and (lhs == "]c" or lhs == "[c") then
        vim.cmd("normal! " .. vim.v.count1 .. lhs)
      else
        fn(query, group)
      end
    end, { desc = desc })
  end

  for key, target in pairs({
    f = { "@call.outer", "function call" },
    m = { "@function.outer", "method/function def" },
    c = { "@class.outer", "class" },
    i = { "@conditional.outer", "conditional" },
    l = { "@loop.outer", "loop" },
  }) do
    local query, name = target[1], target[2]
    motion("]" .. key, move.goto_next_start, query, "textobjects", "Next " .. name .. " start")
    motion("]" .. key:upper(), move.goto_next_end, query, "textobjects", "Next " .. name .. " end")
    motion("[" .. key, move.goto_previous_start, query, "textobjects", "Prev " .. name .. " start")
    motion("[" .. key:upper(), move.goto_previous_end, query, "textobjects", "Prev " .. name .. " end")
  end
  motion("]s", move.goto_next_start, "@local.scope", "locals", "Next scope")
  motion("]z", move.goto_next_start, "@fold", "folds", "Next fold")

  for key, target in pairs({
    a = { "@parameter.inner", "parameter" },
    [":"] = { "@property.outer", "object property" },
    m = { "@function.outer", "function" },
  }) do
    map("n", "<leader>n" .. key, function()
      swap.swap_next(target[1])
    end, { desc = "Swap " .. target[2] .. " with next" })
    map("n", "<leader>p" .. key, function()
      swap.swap_previous(target[1])
    end, { desc = "Swap " .. target[2] .. " with previous" })
  end

  -- ; and , repeat the last jump, including f/F/t/T.
  local again = require("nvim-treesitter-textobjects.repeatable_move")
  map({ "n", "x", "o" }, ";", again.repeat_last_move)
  map({ "n", "x", "o" }, ",", again.repeat_last_move_opposite)
  for _, key in ipairs({ "f", "F", "t", "T" }) do
    map({ "n", "x", "o" }, key, again["builtin_" .. key .. "_expr"], { expr = true })
  end
end

return {
  {
    "nvim-treesitter/nvim-treesitter",
    branch = "main",
    lazy = false,
    config = function()
      vim.api.nvim_create_autocmd("FileType", {
        group = vim.api.nvim_create_augroup("portable_treesitter", {}),
        callback = function(ev)
          if not pcall(vim.treesitter.start, ev.buf) then
            return
          end
          local lang = vim.treesitter.language.get_lang(ev.match)
          if lang and vim.treesitter.query.get(lang, "indents") then
            vim.bo[ev.buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
          end
        end,
      })
    end,
  },
  {
    "nvim-treesitter/nvim-treesitter-textobjects",
    branch = "main",
    event = { "BufReadPre", "BufNewFile" },
    config = textobjects,
  },
}
