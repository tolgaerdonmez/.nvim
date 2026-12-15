-- JSON as VS Code and TypeScript write it: with comments and trailing commas.
local M = {}

function M.decode(text)
  local out, i = {}, 1
  while i <= #text do
    local char, pair = text:sub(i, i), text:sub(i, i + 1)
    if char == '"' then
      local j = i + 1
      while j <= #text and text:sub(j, j) ~= '"' do
        j = j + (text:sub(j, j) == "\\" and 2 or 1)
      end
      out[#out + 1] = text:sub(i, j)
      i = j + 1
    elseif pair == "//" then
      i = text:find("\n", i, true) or #text + 1
    elseif pair == "/*" then
      local _, last = text:find("*/", i + 2, true)
      i = (last or #text) + 1
    else
      if char == "}" or char == "]" then
        local k = #out
        while k > 0 and out[k]:match("^%s$") do
          k = k - 1
        end
        if out[k] == "," then
          out[k] = ""
        end
      end
      out[#out + 1] = char
      i = i + 1
    end
  end
  return vim.json.decode(table.concat(out), { luanil = { object = true } })
end

function M.read(path)
  return M.decode(table.concat(vim.fn.readfile(path), "\n"))
end

return M
