local store = require("todo.store")

local TodoList = {}
TodoList.__index = TodoList

local function trim(text)
  return store.trim(text)
end

function TodoList.new(opts)
  opts = opts or {}
  local self = setmetatable({}, TodoList)
  self.file = store.expand(opts.file)
  self.items = (self.file and store.load(self.file)) or {}
  for _, item in ipairs(opts.items or {}) do
    self:add(item.text, item.done)
  end
  return self
end

function TodoList:add(text, done)
  if type(text) ~= "string" then
    return nil, "todo text must be a string"
  end
  text = trim(text)
  if text == "" then
    return nil, "todo text cannot be empty"
  end
  local item = { text = text, done = done == true }
  self.items[#self.items + 1] = item
  return item
end

function TodoList:get(index)
  return self.items[index]
end

function TodoList:toggle(index)
  local item = self.items[index]
  if not item then
    return nil, "no todo at index " .. tostring(index)
  end
  item.done = not item.done
  return item
end

function TodoList:remove(index)
  if not self.items[index] then
    return nil, "no todo at index " .. tostring(index)
  end
  return table.remove(self.items, index)
end

function TodoList:count()
  local done = 0
  for _, item in ipairs(self.items) do
    if item.done then
      done = done + 1
    end
  end
  return { total = #self.items, done = done, pending = #self.items - done }
end

function TodoList:clear_done()
  local kept = {}
  local removed = 0
  for _, item in ipairs(self.items) do
    if item.done then
      removed = removed + 1
    else
      kept[#kept + 1] = item
    end
  end
  self.items = kept
  return removed
end

function TodoList:sort_pending_first()
  local pending, done = {}, {}
  for _, item in ipairs(self.items) do
    if item.done then
      done[#done + 1] = item
    else
      pending[#pending + 1] = item
    end
  end
  self.items = {}
  for _, item in ipairs(pending) do
    self.items[#self.items + 1] = item
  end
  for _, item in ipairs(done) do
    self.items[#self.items + 1] = item
  end
  return self
end

function TodoList:save(path)
  path = store.expand(path or self.file)
  if not path then
    return nil, "no file configured"
  end
  store.save(path, self.items)
  return true
end

return TodoList
