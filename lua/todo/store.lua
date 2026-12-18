local M = {}

local MARK_DONE = "[x]"
local MARK_PENDING = "[ ]"
local temp_counter = 0

local function trim(s)
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

M.trim = trim

local function home_dir()
  local home = os.getenv("HOME")
  if not home or home == "" then
    home = os.getenv("USERPROFILE")
  end
  return home
end

function M.expand(path)
  if type(path) ~= "string" then
    return path
  end
  if path == "~" or path:sub(1, 2) == "~/" or path:sub(1, 2) == "~\\" then
    local home = home_dir()
    if home and home ~= "" then
      return home .. path:sub(2)
    end
  end
  return path
end

function M.parent_dir(path)
  if type(path) ~= "string" then
    return nil
  end
  return path:match("^(.*)[/\\][^/\\]+$")
end

local function shell_quote(value)
  return "'" .. tostring(value):gsub("'", "'\\''") .. "'"
end

function M.ensure_parent_dir(path)
  local dir = M.parent_dir(path)
  if not dir or dir == "" or dir == "." then
    return true
  end
  if vim and vim.fn and vim.fn.mkdir then
    local ok, err = pcall(vim.fn.mkdir, dir, "p")
    if not ok then
      return nil, tostring(err)
    end
    return true
  end
  if package.config and package.config:sub(1, 1) == "/" then
    local result = os.execute("mkdir -p " .. shell_quote(dir))
    local success = result == true or result == 0
    if not success then
      return nil, "cannot create directory " .. dir
    end
  end
  return true
end

local function sanitize_text(text)
  if type(text) ~= "string" then
    text = tostring(text or "")
  end
  return (text:gsub("[\r\n]+", " "))
end

local function format_item(item)
  local mark = item.done and MARK_DONE or MARK_PENDING
  return string.format("- %s %s", mark, sanitize_text(item.text))
end

local function split_lines(content)
  local lines = {}
  if content == "" then
    return lines, "\n", false
  end
  local eol = content:find("\r\n", 1, true) and "\r\n" or "\n"
  local trailing = content:sub(-1) == "\n"
  local pos = 1
  local length = #content
  while pos <= length do
    local nl = content:find("\n", pos, true)
    if nl then
      local line = content:sub(pos, nl - 1)
      if line:sub(-1) == "\r" then
        line = line:sub(1, -2)
      end
      lines[#lines + 1] = line
      pos = nl + 1
    else
      lines[#lines + 1] = content:sub(pos)
      pos = length + 1
    end
  end
  return lines, eol, trailing
end

function M.parse_document(content)
  local raw_lines, eol, trailing = split_lines(content)
  local tokens = {}
  local items = {}
  for _, line in ipairs(raw_lines) do
    local mark, text = line:match("^%s*-%s+%[(.)%]%s*(.*)$")
    if mark then
      local item = {
        text = trim(text),
        done = mark:lower() == "x",
      }
      items[#items + 1] = item
      tokens[#tokens + 1] = { item = item }
    else
      tokens[#tokens + 1] = { raw = line }
    end
  end
  return {
    lines = tokens,
    items = items,
    eol = eol,
    trailing = trailing,
  }
end

function M.serialize_document(doc)
  local out = {}
  for _, token in ipairs(doc.lines or {}) do
    if token.item then
      out[#out + 1] = format_item(token.item)
    elseif token.raw ~= nil then
      out[#out + 1] = token.raw
    end
  end
  if #out == 0 then
    return ""
  end
  local eol = doc.eol or "\n"
  local content = table.concat(out, eol)
  if doc.trailing ~= false then
    content = content .. eol
  end
  return content
end

function M.parse(content)
  return M.parse_document(content or "").items
end

function M.serialize(todos)
  local lines = {}
  for _, item in ipairs(todos or {}) do
    lines[#lines + 1] = format_item(item)
  end
  if #lines == 0 then
    return ""
  end
  return table.concat(lines, "\n") .. "\n"
end

function M.load_document(path)
  path = M.expand(path)
  if type(path) ~= "string" or path == "" then
    return nil, "invalid path"
  end
  local fh, err = io.open(path, "r")
  if not fh then
    return nil, err or ("cannot open " .. path)
  end
  local content = fh:read("*a")
  fh:close()
  if type(content) ~= "string" then
    return nil, "cannot read " .. path
  end
  return M.parse_document(content)
end

function M.load(path)
  local doc = M.load_document(path)
  if not doc then
    return nil
  end
  return doc.items
end

function M.mtime(path)
  path = M.expand(path)
  if type(path) ~= "string" then
    return nil
  end
  if vim then
    local uv = vim.uv or vim.loop
    if uv and uv.fs_stat then
      local stat = uv.fs_stat(path)
      if stat and stat.mtime then
        return tostring(stat.mtime.sec) .. ":" .. tostring(stat.mtime.nsec or 0)
      end
      return nil
    end
    if vim.fn and vim.fn.getftime then
      local ok, value = pcall(vim.fn.getftime, path)
      if ok and value and value >= 0 then
        return tostring(value)
      end
    end
  end
  return nil
end

local function write_atomic(path, content)
  if type(path) ~= "string" or path == "" then
    return nil, "invalid path"
  end
  local ok, err = M.ensure_parent_dir(path)
  if not ok then
    return nil, err
  end
  temp_counter = temp_counter + 1
  local tmp = path .. ".tmp." .. tostring(os.time()) .. "." .. tostring(temp_counter)
  local fh, open_err = io.open(tmp, "w")
  if not fh then
    return nil, open_err or ("cannot open " .. path .. " for writing")
  end
  local wrote, write_err = fh:write(content)
  if not wrote then
    fh:close()
    os.remove(tmp)
    return nil, write_err or ("cannot write " .. path)
  end
  local closed, close_err = fh:close()
  if not closed then
    os.remove(tmp)
    return nil, close_err or ("cannot close " .. path)
  end
  local renamed, rename_err = os.rename(tmp, path)
  if not renamed and vim then
    local uv = vim.uv or vim.loop
    if uv and uv.fs_rename then
      local uv_ok, uv_err = uv.fs_rename(tmp, path)
      renamed = uv_ok ~= nil and uv_ok ~= false
      rename_err = uv_err
    end
  end
  if not renamed then
    os.remove(tmp)
    return nil, rename_err or ("cannot replace " .. path)
  end
  return true
end

function M.save_document(path, doc)
  path = M.expand(path)
  local content = M.serialize_document(doc)
  return write_atomic(path, content)
end

function M.save(path, todos)
  path = M.expand(path)
  local content = M.serialize(todos)
  return write_atomic(path, content)
end

return M
