local store = require("todo.store")
local TodoList = require("todo.todo")

local M = {
  _VERSION = "0.2.0",
  TodoList = TodoList,
  store = store,
}

local function deep_copy(value)
  if type(value) ~= "table" then
    return value
  end
  local copy = {}
  for k, v in pairs(value) do
    copy[k] = deep_copy(v)
  end
  return copy
end

local function default_file()
  local home = os.getenv("HOME")
  if not home or home == "" then
    home = os.getenv("USERPROFILE")
  end
  local legacy = (home and home ~= "" and home or ".") .. "/.todos.txt"
  if vim and vim.fn and vim.fn.stdpath then
    local ok, data = pcall(vim.fn.stdpath, "data")
    if ok and type(data) == "string" and data ~= "" then
      local path = data .. "/todo.txt"
      local f = io.open(path, "r")
      if f then
        f:close()
        return path
      end
      local lf = io.open(legacy, "r")
      if lf then
        lf:close()
        return legacy
      end
      return path
    end
  end
  return legacy
end

M.defaults = {
  file = default_file(),
  sort_pending_first = false,
  keymaps = {
    toggle = "<CR>",
    delete = "d",
    add = "a",
    edit = "e",
    clear_done = "C",
    undo = "u",
    move_up = "K",
    move_down = "J",
    sort = "s",
    reload = "R",
    close = { "q", "<Esc>" },
    help = "?",
  },
  window = {
    width = 64,
    height = 15,
    border = "rounded",
    title = "Todo",
  },
}

M.opts = deep_copy(M.defaults)

local function validate_keys(action, value)
  if value == false then
    return
  end
  if type(value) == "string" then
    return
  end
  if type(value) == "table" then
    for _, key in ipairs(value) do
      if type(key) ~= "string" then
        error("todo.setup: keymaps." .. action .. " must contain only strings", 3)
      end
    end
    return
  end
  error("todo.setup: keymaps." .. action .. " must be a string, list of strings, or false", 3)
end

local function merge_keymaps(base, override)
  if override == false then
    return false
  end
  if type(override) ~= "table" then
    error("todo.setup: keymaps must be a table or false", 3)
  end
  local merged = deep_copy(base)
  for action, value in pairs(override) do
    validate_keys(tostring(action), value)
    merged[action] = deep_copy(value)
  end
  return merged
end

local function merge_window(base, override)
  if type(override) ~= "table" then
    error("todo.setup: window must be a table", 3)
  end
  local merged = deep_copy(base)
  for key, value in pairs(override) do
    if key == "width" or key == "height" then
      if type(value) ~= "number" or value < 1 or value ~= math.floor(value) then
        error("todo.setup: window." .. key .. " must be a positive integer", 3)
      end
    elseif key == "title" then
      if type(value) ~= "string" then
        error("todo.setup: window.title must be a string", 3)
      end
    elseif key == "border" then
      if type(value) ~= "string" and type(value) ~= "table" then
        error("todo.setup: window.border must be a string or table", 3)
      end
    else
      error("todo.setup: unknown window option '" .. tostring(key) .. "'", 3)
    end
    merged[key] = deep_copy(value)
  end
  return merged
end

local allowed_options = {
  file = true,
  keymaps = true,
  window = true,
  sort_pending_first = true,
}

local shared

function M.setup(opts)
  if opts ~= nil and type(opts) ~= "table" then
    error("todo.setup: opts must be a table", 2)
  end
  opts = opts or {}
  for key in pairs(opts) do
    if not allowed_options[key] then
      error("todo.setup: unknown option '" .. tostring(key) .. "'", 2)
    end
  end
  local config = deep_copy(M.defaults)
  if opts.file ~= nil then
    if type(opts.file) ~= "string" or opts.file == "" then
      error("todo.setup: file must be a non-empty string", 2)
    end
    config.file = opts.file
  end
  if opts.keymaps ~= nil then
    config.keymaps = merge_keymaps(M.defaults.keymaps, opts.keymaps)
  end
  if opts.window ~= nil then
    config.window = merge_window(M.defaults.window, opts.window)
  end
  if opts.sort_pending_first ~= nil then
    if type(opts.sort_pending_first) ~= "boolean" then
      error("todo.setup: sort_pending_first must be a boolean", 2)
    end
    config.sort_pending_first = opts.sort_pending_first
  end
  M.opts = config
  shared = nil
  if vim and vim.fn then
    pcall(store.ensure_parent_dir, store.expand(config.file))
  end
  return M
end

function M.get_config()
  return M.opts
end

function M.get_instance()
  if not shared then
    shared = TodoList.new({
      file = M.opts.file or M.defaults.file,
    })
  end
  return shared
end

function M.count()
  return M.get_instance():count()
end

return M
