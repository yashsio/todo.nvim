local store = require("todo.store")

local TodoList = {}
TodoList.__index = TodoList

local function trim(text)
  return store.trim(text)
end

local function empty_doc()
  return { lines = {}, items = {}, eol = "\n", trailing = true }
end

local function sync_doc_items(self)
  local lines = self._doc.lines
  local slots = {}
  for i, token in ipairs(lines) do
    if token.item then
      slots[#slots + 1] = i
    end
  end
  if #slots > #self.items then
    for k = #slots, #self.items + 1, -1 do
      table.remove(lines, slots[k])
    end
  end
  for i, item in ipairs(self.items) do
    if slots[i] then
      lines[slots[i]].item = item
    else
      lines[#lines + 1] = { item = item }
    end
  end
end

local function find_item_token(self, item)
  for i, token in ipairs(self._doc.lines) do
    if token.item == item then
      return i
    end
  end
  return nil
end

local function validate_text(text)
  if type(text) ~= "string" then
    return nil, "todo text must be a string"
  end
  local trimmed = trim(text)
  if trimmed == "" then
    return nil, "todo text cannot be empty"
  end
  if trimmed:find("[\r\n]") then
    return nil, "todo text must be a single line"
  end
  return trimmed
end

function TodoList.new(opts)
  opts = opts or {}
  local self = setmetatable({}, TodoList)
  self.file = store.expand(opts.file)
  self._doc = empty_doc()
  self._dirty = false
  self._exists = false
  self._mtime = nil
  if self.file then
    local doc, err = store.load_document(self.file)
    if doc then
      self._doc = doc
      self._exists = true
      self._mtime = store.mtime(self.file)
    elseif err and not err:match("No such file") then
      self._load_error = err
    end
  end
  self.items = {}
  for _, token in ipairs(self._doc.lines) do
    if token.item then
      self.items[#self.items + 1] = token.item
    end
  end
  for _, item in ipairs(opts.items or {}) do
    self:add(item.text, item.done)
  end
  return self
end

function TodoList:add(text, done)
  local valid, err = validate_text(text)
  if not valid then
    return nil, err
  end
  local item = { text = valid, done = done == true }
  self.items[#self.items + 1] = item
  self._doc.lines[#self._doc.lines + 1] = { item = item }
  self._dirty = true
  return item
end

function TodoList:get(index)
  return self.items[index]
end

function TodoList:update(index, text)
  local item = self.items[index]
  if not item then
    return nil, "no todo at index " .. tostring(index)
  end
  local valid, err = validate_text(text)
  if not valid then
    return nil, err
  end
  item.text = valid
  self._dirty = true
  return item
end

function TodoList:toggle(index)
  local item = self.items[index]
  if not item then
    return nil, "no todo at index " .. tostring(index)
  end
  item.done = not item.done
  self._dirty = true
  return item
end

function TodoList:remove(index)
  local item = self.items[index]
  if not item then
    return nil, "no todo at index " .. tostring(index)
  end
  table.remove(self.items, index)
  local token_index = find_item_token(self, item)
  if token_index then
    table.remove(self._doc.lines, token_index)
  end
  self._dirty = true
  return item
end

function TodoList:move(index, delta)
  local item = self.items[index]
  if not item then
    return nil, "no todo at index " .. tostring(index)
  end
  if type(delta) ~= "number" or delta ~= math.floor(delta) then
    return nil, "delta must be an integer"
  end
  local target = index + delta
  if target < 1 or target > #self.items then
    return nil, "cannot move todo outside the list"
  end
  if target == index then
    return item
  end
  table.remove(self.items, index)
  table.insert(self.items, target, item)
  sync_doc_items(self)
  self._dirty = true
  return item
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
  local kept_items = {}
  local kept_lines = {}
  local removed = 0
  for _, item in ipairs(self.items) do
    if item.done then
      removed = removed + 1
    else
      kept_items[#kept_items + 1] = item
    end
  end
  for _, token in ipairs(self._doc.lines) do
    if token.item then
      if not token.item.done then
        kept_lines[#kept_lines + 1] = token
      end
    else
      kept_lines[#kept_lines + 1] = token
    end
  end
  self.items = kept_items
  self._doc.lines = kept_lines
  if removed > 0 then
    self._dirty = true
  end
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
  local reordered = {}
  for _, item in ipairs(pending) do
    reordered[#reordered + 1] = item
  end
  for _, item in ipairs(done) do
    reordered[#reordered + 1] = item
  end
  local changed = false
  for i, item in ipairs(reordered) do
    if self.items[i] ~= item then
      changed = true
      break
    end
  end
  if changed then
    self.items = reordered
    sync_doc_items(self)
    self._dirty = true
  end
  return self
end

function TodoList:snapshot()
  local items = {}
  local index_by_item = {}
  for i, item in ipairs(self.items) do
    items[i] = { text = item.text, done = item.done == true }
    index_by_item[item] = i
  end
  local layout = {}
  for _, token in ipairs(self._doc.lines) do
    if token.item then
      local idx = index_by_item[token.item]
      if idx then
        layout[#layout + 1] = { item_index = idx }
      end
    else
      layout[#layout + 1] = { raw = token.raw }
    end
  end
  return {
    items = items,
    layout = layout,
    eol = self._doc.eol,
    trailing = self._doc.trailing ~= false,
  }
end

function TodoList:restore(snapshot)
  if type(snapshot) ~= "table" or type(snapshot.items) ~= "table" then
    return nil, "invalid snapshot"
  end
  local items = {}
  for i, item in ipairs(snapshot.items) do
    items[i] = { text = item.text, done = item.done == true }
  end
  local lines = {}
  if type(snapshot.layout) == "table" then
    for _, entry in ipairs(snapshot.layout) do
      if entry.raw ~= nil then
        lines[#lines + 1] = { raw = entry.raw }
      elseif entry.item_index then
        local item = items[entry.item_index]
        if item then
          lines[#lines + 1] = { item = item }
        end
      end
    end
  else
    for _, item in ipairs(items) do
      lines[#lines + 1] = { item = item }
    end
  end
  self.items = items
  self._doc = {
    lines = lines,
    items = items,
    eol = snapshot.eol or self._doc.eol or "\n",
    trailing = snapshot.trailing ~= false,
  }
  self._dirty = true
  return self
end

function TodoList:is_dirty()
  return self._dirty == true
end

function TodoList:is_disk_changed()
  if not self.file then
    return false
  end
  local current = store.mtime(self.file)
  if self._exists then
    if self._mtime == nil then
      return false
    end
    return current ~= self._mtime
  end
  return current ~= nil
end

function TodoList:reload()
  if not self.file then
    return nil, "no file configured"
  end
  local doc, err = store.load_document(self.file)
  if not doc then
    return nil, err or ("cannot read " .. self.file)
  end
  self._doc = doc
  self.items = {}
  for _, token in ipairs(self._doc.lines) do
    if token.item then
      self.items[#self.items + 1] = token.item
    end
  end
  self._exists = true
  self._mtime = store.mtime(self.file)
  self._dirty = false
  return true
end

function TodoList:save(path)
  path = store.expand(path or self.file)
  if not path then
    return nil, "no file configured"
  end
  if path == "" then
    return nil, "invalid file path"
  end
  if path == self.file then
    local current = store.mtime(path)
    if self._exists then
      if current ~= nil and self._mtime ~= nil and current ~= self._mtime then
        return nil, "file changed on disk; reload before saving"
      end
    elseif current ~= nil then
      return nil, "file was created on disk; reload before saving"
    end
  end
  local ok, err = store.save_document(path, self._doc)
  if not ok then
    return nil, err or ("cannot save " .. path)
  end
  if path == self.file then
    self._exists = true
    self._mtime = store.mtime(path)
    self._dirty = false
  end
  return true
end

return TodoList
