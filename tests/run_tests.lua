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

local function write_file(path, content)
  local fh = assert(io.open(path, "w"))
  fh:write(content)
  fh:close()
end

local function read_file(path)
  local fh = assert(io.open(path, "r"))
  local content = fh:read("*a")
  fh:close()
  return content
end

local function cleanup_dir(path)
  if package.config and package.config:sub(1, 1) == "/" then
    os.execute("rm -rf '" .. tostring(path):gsub("'", "'\\''") .. "'")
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

check("parse_document preserves non-todo lines and line endings", function()
  local raw = "# Title\r\n\r\n- [ ] first\r\nsome note\r\n- [X] second\r\n"
  local doc = store.parse_document(raw)
  eq(#doc.items, 2)
  eq(doc.eol, "\r\n")
  eq(doc.trailing, true)
  eq(
    store.serialize_document(doc),
    "# Title\r\n\r\n- [ ] first\r\nsome note\r\n- [x] second\r\n"
  )

  local doc_no_nl = store.parse_document("- [ ] lonely")
  eq(doc_no_nl.trailing, false)
  eq(store.serialize_document(doc_no_nl), "- [ ] lonely")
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

check("empty lists serialize to empty content", function()
  eq(store.serialize({}), "")
  eq(store.serialize_document({ lines = {}, eol = "\n", trailing = true }), "")
end)

check("serialize sanitizes newlines in item text", function()
  local content = store.serialize({ { text = "a\nb\rc", done = false } })
  eq(content, "- [ ] a b c\n")
  local back = store.parse(content)
  eq(#back, 1)
  eq(back[1].text, "a b c")
end)

check("load returns nil for missing file", function()
  eq(store.load("/nonexistent/nope.todos"), nil)
end)

check("save and load a file", function()
  local path = os.tmpname()
  local ok = store.save(path, { { text = "persisted", done = true } })
  eq(ok, true)
  local items = store.load(path)
  eq(#items, 1)
  eq(items[1].text, "persisted")
  eq(items[1].done, true)
  os.remove(path)
end)

check("save creates missing parent directories", function()
  local base = os.tmpname()
  os.remove(base)
  local path = base .. "/nested/deeper/todos.txt"
  local ok, err = store.save(path, { { text = "nested", done = false } })
  assert(ok, err)
  local items = store.load(path)
  eq(#items, 1)
  eq(items[1].text, "nested")
  cleanup_dir(base)
end)

check("save reports errors instead of throwing", function()
  local blocker = os.tmpname()
  write_file(blocker, "not a directory")
  local ok, err = store.save(blocker .. "/nested/todo.txt", { { text = "x" } })
  eq(ok, nil)
  assert(type(err) == "string" and err ~= "")
  os.remove(blocker)
end)

check("expand handles ~ and leaves other paths alone", function()
  local home = os.getenv("HOME") or os.getenv("USERPROFILE")
  if home and home ~= "" then
    eq(store.expand("~/notes.txt"), home .. "/notes.txt")
    eq(store.expand("~"), home)
  end
  eq(store.expand("/tmp/x"), "/tmp/x")
  eq(store.expand("relative/x"), "relative/x")
  eq(store.expand(nil), nil)
end)

check("add trims whitespace and rejects blank text", function()
  local list = TodoList.new()
  local item = list:add("  wash dishes  ")
  eq(item.text, "wash dishes")
  eq(item.done, false)
  eq(list:add("   "), nil)
  eq(list:add("line one\nline two"), nil)
  eq(list:add(42), nil)
  eq(list:count().total, 1)
end)

check("update edits text and validates input", function()
  local list = TodoList.new()
  list:add("task")
  local item = list:update(1, "  renamed  ")
  eq(item.text, "renamed")
  eq(list:update(1, "  "), nil)
  eq(list:update(1, "a\nb"), nil)
  eq(list:update(9, "nope"), nil)
  eq(list:get(1).text, "renamed")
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
  eq(list:remove(99), nil)
end)

check("move reorders items and rejects invalid moves", function()
  local list = TodoList.new()
  list:add("a")
  list:add("b")
  list:add("c")
  eq(list:move(1, 1).text, "a")
  eq(list:get(1).text, "b")
  eq(list:get(2).text, "a")
  eq(list:move(3, -2).text, "c")
  eq(list:get(1).text, "c")
  eq(list:get(2).text, "b")
  eq(list:get(3).text, "a")
  eq(list:move(1, -1), nil)
  eq(list:move(3, 1), nil)
  eq(list:move(1, 1.5), nil)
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

check("non-todo content survives list operations", function()
  local path = os.tmpname()
  write_file(path, "# Notes\n\n- [ ] alpha\ntrailing note\n- [x] beta\n")
  local list = TodoList.new({ file = path })
  eq(#list.items, 2)
  list:remove(1)
  local added = list:add("gamma")
  assert(added)
  list:sort_pending_first()
  assert(list:save())
  eq(read_file(path), "# Notes\n\ntrailing note\n- [ ] gamma\n- [x] beta\n")
  os.remove(path)
end)

check("snapshot and restore preserve raw lines and state", function()
  local path = os.tmpname()
  local original = "# notes\n- [ ] a\n# mid\n- [x] b\n"
  write_file(path, original)
  local list = TodoList.new({ file = path })
  local snap = list:snapshot()
  list:toggle(2)
  list:remove(1)
  list:add("c")
  assert(list:restore(snap))
  eq(list:count().total, 2)
  eq(list:get(1).text, "a")
  eq(list:get(2).text, "b")
  eq(list:get(2).done, true)
  assert(list:save())
  eq(read_file(path), original)
  eq(list:restore("bad"), nil)
  os.remove(path)
end)

check("dirty tracking follows mutations and saves", function()
  local path = os.tmpname()
  write_file(path, "- [ ] a\n")
  local list = TodoList.new({ file = path })
  eq(list:is_dirty(), false)
  list:add("b")
  eq(list:is_dirty(), true)
  assert(list:save())
  eq(list:is_dirty(), false)
  list:update(1, "changed")
  eq(list:is_dirty(), true)
  os.remove(path)
end)

check("reload picks up external changes", function()
  local path = os.tmpname()
  write_file(path, "- [ ] old\n")
  local list = TodoList.new({ file = path })
  write_file(path, "# header\n- [x] new\n")
  eq(list:reload(), true)
  eq(#list.items, 1)
  eq(list:get(1).text, "new")
  eq(list:get(1).done, true)
  eq(list:is_dirty(), false)
  assert(list:save())
  eq(read_file(path), "# header\n- [x] new\n")
  os.remove(path)
  eq(list:reload(), nil)
end)

check("save detects external file changes when mtime is available", function()
  local path = os.tmpname()
  write_file(path, "- [ ] a\n")
  local list = TodoList.new({ file = path })
  if store.mtime(path) then
    if vim and vim.uv and vim.uv.sleep then
      vim.uv.sleep(5)
    elseif package.config and package.config:sub(1, 1) == "/" then
      os.execute("sleep 0.01")
    end
    write_file(path, "- [ ] external\n")
    local before = store.mtime(path)
    list:add("local")
    if before ~= list._mtime then
      local ok, err = list:save()
      eq(ok, nil)
      assert(err:match("changed on disk"))
    end
  end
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

check("setup resets shared instance and replaces options", function()
  local path_a = os.tmpname()
  local path_b = os.tmpname()
  mod.setup({ file = path_a, sort_pending_first = true })
  local first = mod.get_instance()
  first:add("a")
  assert(first:save())
  local stats = mod.count()
  eq(stats.total, 1)
  eq(stats.pending, 1)
  mod.setup({ file = path_b })
  local second = mod.get_instance()
  assert(second ~= first)
  eq(second:count().total, 0)
  eq(mod.get_config().sort_pending_first, false)
  eq(mod.get_config().file, path_b)
  os.remove(path_a)
  os.remove(path_b)
end)

check("setup merges keymaps, window options, and validates input", function()
  local path = os.tmpname()
  mod.setup({
    file = path,
    keymaps = { edit = "E", delete = false },
    window = { width = 50 },
    sort_pending_first = true,
  })
  local config = mod.get_config()
  eq(config.keymaps.edit, "E")
  eq(config.keymaps.delete, false)
  eq(config.keymaps.toggle, "<CR>")
  eq(config.window.width, 50)
  eq(config.window.border, "rounded")
  eq(config.sort_pending_first, true)

  mod.setup({ file = path, keymaps = false })
  eq(mod.get_config().keymaps, false)
  eq(mod.get_config().window.width, mod.defaults.window.width)

  assert(not pcall(mod.setup, { unknown = true }))
  assert(not pcall(mod.setup, { file = "" }))
  assert(not pcall(mod.setup, { keymaps = "nope" }))
  assert(not pcall(mod.setup, { window = { width = 0 } }))
  assert(not pcall(mod.setup, { window = { bogus = 1 } }))
  assert(not pcall(mod.setup, "nope"))
  os.remove(path)
end)

print(string.format("%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
