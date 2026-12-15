-- Run by install.sh inside the real config, once per phase.
local phase = vim.env.NVIM_PORTABLE_INSTALL

local function out(message)
  io.stdout:write(message .. "\n")
end

local function run(cmd, cwd)
  local result = vim.system(cmd, { cwd = cwd, text = true }):wait()
  if result.code ~= 0 then
    error(table.concat(cmd, " ") .. "\n" .. (result.stderr or "") .. (result.stdout or ""), 0)
  end
  return vim.trim(result.stdout)
end

local function plugins()
  -- lazy.nvim has already cloned whatever was missing, at the locked commits, while starting.
  local lock = vim.json.decode(table.concat(vim.fn.readfile(vim.fn.stdpath("config") .. "/lazy-lock.json"), "\n"))
  local installed = require("lazy.core.config").plugins

  local function drifted()
    local names = {}
    for name, plugin in pairs(installed) do
      assert(lock[name], name .. " has no entry in lazy-lock.json")
      if run({ "git", "-C", plugin.dir, "rev-parse", "HEAD" }) ~= lock[name].commit then
        names[#names + 1] = name
      end
    end
    return names
  end

  local names = drifted()
  if #names > 0 then
    out("Moving to the locked commit: " .. table.concat(names, ", "))
    require("lazy").restore({ wait = true, show = false, plugins = names })
    names = drifted()
    assert(#names == 0, "not at the locked commit: " .. table.concat(names, ", "))
  end

  local fzf = installed["telescope-fzf-native.nvim"].dir
  if not vim.uv.fs_stat(fzf .. "/build/libfzf.so") then
    run({ "make" }, fzf)
  end
  out(("%d plugins at their locked commits"):format(vim.tbl_count(installed)))
end

local function parsers()
  local languages = require("portable.languages")
  local treesitter = require("nvim-treesitter")
  local dir = vim.fn.stdpath("data") .. "/site/parser/"
  local missing = vim.tbl_filter(function(language)
    return not vim.uv.fs_stat(dir .. language .. ".so")
  end, languages)
  local function finish(task)
    assert(task:wait(15 * 60 * 1000), "some syntax parsers failed to build, see the messages above")
  end
  finish(treesitter.install(missing, { force = true, max_jobs = 4 }))
  -- Rebuilds the ones whose revision the locked commit changed.
  finish(treesitter.update(languages, { max_jobs = 4 }))
  for _, language in ipairs(languages) do
    -- By path: Neovim does not notice files that appeared on the runtime path after it started.
    local ok, err = vim.treesitter.language.add(language, { path = dir .. language .. ".so" })
    assert(ok, "parser does not load: " .. language .. " " .. tostring(err))
  end
  out(("%d syntax parsers built"):format(#languages))
end

local ok, err = xpcall(phase == "parsers" and parsers or plugins, function(e)
  return type(e) == "string" and e or vim.inspect(e)
end)
if not ok then
  io.stderr:write("\n" .. err .. "\n")
  vim.cmd("cquit 1")
end
vim.cmd("qall!")
