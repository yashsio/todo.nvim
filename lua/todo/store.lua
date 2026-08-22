local M = {}

local MARK_DONE = "[x]"
local MARK_PENDING = "[ ]"

local function trim(s)
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

M.trim = trim

function M.expand(path)
  if type(path) ~= "string" then
    return path
  end
  if path == "~" or path:sub(1, 2) == "~/" then
    local home = os.getenv("HOME")
    if home and home ~= "" then
      return home .. path:sub(2)
    end
  end
  return path
end

function M.serialize(todos)
  local lines = {}
  for _, item in ipairs(todos) do
    lines[#lines + 1] = string.format(
      "- %s %s",
      item.done and MARK_DONE or MARK_PENDING,
      item.text
    )
  end
  return table.concat(lines, "\n") .. "\n"
end

function M.parse(content)
  local todos = {}
  for line in content:gmatch("[^\r\n]+") do
    local mark, text = line:match("^%s*-%s+%[(.)%]%s*(.*)$")
    if mark then
      todos[#todos + 1] = {
        text = trim(text),
        done = mark:lower() == "x",
      }
    end
  end
  return todos
end

function M.load(path)
  local fh = io.open(path, "r")
  if not fh then
    return nil
  end
  local content = fh:read("*a")
  fh:close()
  return M.parse(content)
end

function M.save(path, todos)
  local fh = assert(io.open(path, "w"), "cannot open " .. path .. " for writing")
  fh:write(M.serialize(todos))
  fh:close()
  return true
end

return M
