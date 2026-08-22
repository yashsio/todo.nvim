local store = require("todo.store")
local TodoList = require("todo.todo")

local M = {
  _VERSION = "0.1.0",
  TodoList = TodoList,
  store = store,
  defaults = {
    file = (os.getenv("HOME") or ".") .. "/.todos.txt",
  },
  opts = {},
}

function M.setup(opts)
  for key, value in pairs(opts or {}) do
    M.opts[key] = value
  end
end

local shared

function M.get_instance()
  if not shared then
    shared = TodoList.new({
      file = M.opts.file or M.defaults.file,
    })
  end
  return shared
end

return M
