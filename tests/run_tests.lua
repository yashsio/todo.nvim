package.path = "lua/?.lua;lua/?/init.lua;" .. package.path

local store = require("todo.store")
local TodoList = require("todo.todo")
local mod = require("todo")

local passed, failed = 0, 0

local function check(label, fn)
  local ok, err = pcall(fn)
  if ok then
    passed = passed + 1
  else
    failed = failed + 1
    print("FAIL: " .. label .. " - " .. tostring(err))
  end
end

local function eq(actual, expected)
  if actual ~= expected then
    error("expected " .. tostring(expected) .. ", got " .. tostring(actual), 2)
  end
end

check("parse reads done and pending items", function()
  local items = store.parse("# notes\n\n- [ ] alpha\n- [x] beta\n")
  eq(#items, 2)
  eq(items[1].text, "alpha")
  eq(items[1].done, false)
  eq(items[2].text, "beta")
  eq(items[2].done, true)
end)

check("serialize roundtrips through parse", function()
  local items = {
    { text = "first", done = false },
    { text = "second", done = true },
  }
  local back = store.parse(store.serialize(items))
  eq(#back, 2)
  eq(back[1].text, "first")
  eq(back[1].done, false)
  eq(back[2].text, "second")
  eq(back[2].done, true)
end)

check("load returns nil for missing file", function()
  eq(store.load("/nonexistent/nope.todos"), nil)
end)

check("save and load a file", function()
  local path = os.tmpname()
  store.save(path, { { text = "persisted", done = true } })
  local items = store.load(path)
  eq(#items, 1)
  eq(items[1].text, "persisted")
  eq(items[1].done, true)
  os.remove(path)
end)

check("add trims whitespace and rejects blank text", function()
  local list = TodoList.new()
  local item = list:add("  wash dishes  ")
  eq(item.text, "wash dishes")
  eq(item.done, false)
  eq(list:add("   "), nil)
  eq(list:count().total, 1)
end)

check("toggle flips completion state", function()
  local list = TodoList.new()
  list:add("task")
  eq(list:toggle(1).done, true)
  eq(list:toggle(1).done, false)
end)

check("toggle rejects bad indexes", function()
  local list = TodoList.new()
  local _, err = list:toggle(99)
  assert(err ~= nil)
end)

check("remove deletes by index", function()
  local list = TodoList.new()
  list:add("a")
  list:add("b")
  list:add("c")
  local removed = list:remove(2)
  eq(removed.text, "b")
  eq(list:count().total, 2)
  eq(list:get(2).text, "c")
end)

check("count reports totals", function()
  local list = TodoList.new()
  list:add("a")
  list:add("b")
  list:add("c")
  list:toggle(2)
  local stats = list:count()
  eq(stats.total, 3)
  eq(stats.done, 1)
  eq(stats.pending, 2)
end)

check("clear_done removes completed items", function()
  local list = TodoList.new()
  list:add("keep")
  list:add("drop")
  list:toggle(2)
  eq(list:clear_done(), 1)
  eq(list:count().total, 1)
  eq(list:get(1).text, "keep")
end)

check("sort_pending_first groups without losing order", function()
  local list = TodoList.new({
    items = {
      { text = "one" },
      { text = "two", done = true },
      { text = "three" },
      { text = "four", done = true },
    },
  })
  list:sort_pending_first()
  eq(list:get(1).text, "one")
  eq(list:get(2).text, "three")
  eq(list:get(3).text, "two")
  eq(list:get(4).text, "four")
end)

check("new loads from file", function()
  local path = os.tmpname()
  store.save(path, { { text = "from disk", done = false } })
  local list = TodoList.new({ file = path })
  eq(list:count().total, 1)
  eq(list:get(1).text, "from disk")
  os.remove(path)
end)

check("setup and shared instance honor opts.file", function()
  local path = os.tmpname()
  mod.setup({ file = path })
  local inst = mod.get_instance()
  inst:add("singleton")
  assert(inst:save())
  local other = TodoList.new({ file = path })
  eq(other:get(1).text, "singleton")
  os.remove(path)
end)

print(string.format("%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
