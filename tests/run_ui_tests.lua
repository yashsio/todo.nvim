package.path = "lua/?.lua;lua/?/init.lua;" .. package.path

local todo = require("todo")
local ui = require("todo.ui")
dofile("plugin/todo.lua")

local passed, failed = 0, 0
local notifications = {}
local input_queue = {}
local prompt_calls = {}
local active_ui = nil

vim.notify = function(message, level)
  notifications[#notifications + 1] = {
    message = tostring(message),
    level = level,
  }
end

vim.ui.input = function(opts, callback)
  prompt_calls[#prompt_calls + 1] = opts
  local value = table.remove(input_queue, 1)
  callback(value)
end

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

local function assert_true(value, message)
  if not value then
    error(message or "assertion failed", 2)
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

local function temp_file(content)
  local path = os.tmpname()
  os.remove(path)
  if content then
    write_file(path, content)
  end
  return path
end

local function close_active()
  if active_ui and vim.api.nvim_win_is_valid(active_ui.win) then
    pcall(vim.api.nvim_win_close, active_ui.win, true)
  end
  active_ui = nil
end

local function reset_io()
  notifications = {}
  input_queue = {}
  prompt_calls = {}
end

local function open_with(content, opts)
  close_active()
  local path = temp_file(content)
  local setup_opts = { file = path }
  for k, v in pairs(opts or {}) do
    setup_opts[k] = v
  end
  todo.setup(setup_opts)
  reset_io()
  active_ui = ui.open(todo.get_instance())
  return path
end

local function plain_setup(content)
  close_active()
  local path = temp_file(content)
  todo.setup({ file = path })
  reset_io()
  return path
end

local function lines()
  return vim.api.nvim_buf_get_lines(active_ui.buf, 0, -1, false)
end

local function cursor_line()
  return vim.api.nvim_win_get_cursor(active_ui.win)[1]
end

local function press(keys)
  local encoded = vim.api.nvim_replace_termcodes(keys, true, false, true)
  vim.api.nvim_feedkeys(encoded, "mx", false)
end

local function queue_input(value)
  input_queue[#input_queue + 1] = value
end

local function last_notification()
  local last = notifications[#notifications]
  return last and last.message or ""
end

local function stringify(value)
  if type(value) == "string" then
    return value
  end
  if type(value) == "table" then
    local parts = {}
    for _, entry in ipairs(value) do
      parts[#parts + 1] = stringify(entry)
    end
    return table.concat(parts, "")
  end
  return ""
end

check("TodoAdd and prompt add save items including spaces", function()
  local path = plain_setup(nil)
  vim.cmd("TodoAdd buy milk")
  queue_input("  from prompt  ")
  vim.cmd("TodoAdd")
  queue_input("   ")
  vim.cmd("TodoAdd")
  eq(read_file(path), "- [ ] buy milk\n- [ ] from prompt\n")
  eq(vim.trim(prompt_calls[#prompt_calls].prompt), "New todo:")
  os.remove(path)
end)

check("TodoClearDone and TodoSort commands save and notify", function()
  local path = plain_setup("- [x] done\n- [ ] first\n- [ ] second\n")
  vim.cmd("TodoSort")
  eq(read_file(path), "- [ ] first\n- [ ] second\n- [x] done\n")
  assert_true(last_notification():match("sorted"))
  notifications = {}

  vim.cmd("TodoClearDone")
  eq(read_file(path), "- [ ] first\n- [ ] second\n")
  assert_true(last_notification():match("removed 1 completed"))
  notifications = {}

  vim.cmd("TodoClearDone")
  eq(read_file(path), "- [ ] first\n- [ ] second\n")
  assert_true(last_notification():match("no completed todos"))
  os.remove(path)
end)

check("TodoReload command refreshes shared instance from disk", function()
  local path = plain_setup("- [ ] old\n")
  write_file(path, "- [ ] new\n")
  vim.cmd("TodoReload")
  local inst = todo.get_instance()
  eq(#inst.items, 1)
  eq(inst:get(1).text, "new")
  assert_true(last_notification():match("reloaded"))
  os.remove(path)
end)

check("TodoAdd save errors are reported without throwing", function()
  close_active()
  local blocker = os.tmpname()
  write_file(blocker, "file")
  todo.setup({ file = blocker .. "/todo.txt" })
  reset_io()
  vim.cmd("TodoAdd cannot save")
  local last = notifications[#notifications]
  assert_true(last ~= nil, "expected error notification")
  assert_true(last.message:match("Todo:"))
  eq(last.level, vim.log.levels.ERROR)
  os.remove(blocker)
end)

check("opening UI renders items, title, options, and singleton window", function()
  local path = open_with("- [ ] first\n- [x] second\n")
  eq(vim.api.nvim_win_is_valid(active_ui.win), true)
  eq(vim.inspect(lines()), vim.inspect({ "[ ] first", "[x] second" }))
  local config = vim.api.nvim_win_get_config(active_ui.win)
  eq(config.relative, "editor")
  assert_true(stringify(config.title):match("1 pending / 1 done"))
  eq(vim.wo[active_ui.win].wrap, false)
  eq(vim.wo[active_ui.win].cursorline, true)
  eq(vim.bo[active_ui.buf].modifiable, false)

  local again = ui.open(todo.get_instance())
  eq(again.win, active_ui.win)
  local floats = 0
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    local win_config = vim.api.nvim_win_get_config(win)
    if win_config.relative ~= "" then
      floats = floats + 1
    end
  end
  eq(floats, 1)
  os.remove(path)
end)

check("empty list hint and help keymap work", function()
  local path = open_with(nil)
  assert_true(lines()[1]:match("empty"))
  assert_true(lines()[1]:match("press a"))
  press("?")
  assert_true(last_notification():match("toggle done"))
  assert_true(last_notification():match("add todo"))
  os.remove(path)
end)

check("toggle, add, edit, and delete save immediately", function()
  local path = open_with("- [ ] first\n")
  press("<CR>")
  eq(lines()[1], "[x] first")
  eq(read_file(path), "- [x] first\n")
  eq(vim.wo[active_ui.win].cursorline, true)
  local updated_title =
    stringify(vim.api.nvim_win_get_config(active_ui.win).title)
  assert_true(updated_title:match("0 pending / 1 done"))

  queue_input("second")
  press("a")
  eq(vim.inspect(lines()), vim.inspect({ "[x] first", "[ ] second" }))
  eq(read_file(path), "- [x] first\n- [ ] second\n")
  eq(cursor_line(), 2)

  queue_input("edited second")
  press("e")
  eq(lines()[2], "[ ] edited second")
  eq(read_file(path), "- [x] first\n- [ ] edited second\n")

  press("d")
  eq(vim.inspect(lines()), vim.inspect({ "[x] first" }))
  eq(read_file(path), "- [x] first\n")
  os.remove(path)
end)

check("undo restores toggles and deletes", function()
  local path = open_with("- [ ] one\n- [ ] two\n")
  press("<CR>")
  eq(lines()[1], "[x] one")
  press("u")
  eq(lines()[1], "[ ] one")
  eq(read_file(path), "- [ ] one\n- [ ] two\n")

  press("d")
  eq(vim.inspect(lines()), vim.inspect({ "[ ] two" }))
  press("u")
  eq(vim.inspect(lines()), vim.inspect({ "[ ] one", "[ ] two" }))
  eq(read_file(path), "- [ ] one\n- [ ] two\n")
  notifications = {}
  press("u")
  assert_true(last_notification():match("nothing to undo"))
  os.remove(path)
end)

check("move and sort keymaps persist order and track cursor", function()
  local path = open_with("- [ ] one\n- [x] two\n- [ ] three\n")
  queue_input("ONE")
  press("e")
  press("J")
  eq(vim.inspect(lines()), vim.inspect({ "[x] two", "[ ] ONE", "[ ] three" }))
  eq(cursor_line(), 2)

  press("s")
  eq(vim.inspect(lines()), vim.inspect({ "[ ] ONE", "[ ] three", "[x] two" }))
  eq(cursor_line(), 1)
  eq(read_file(path), "- [ ] ONE\n- [ ] three\n- [x] two\n")

  press("C")
  eq(vim.inspect(lines()), vim.inspect({ "[ ] ONE", "[ ] three" }))
  assert_true(last_notification():match("removed 1 completed"))
  press("u")
  eq(#lines(), 3)
  eq(lines()[3], "[x] two")
  os.remove(path)
end)

check("sort_pending_first option sorts after toggling and follows item", function()
  local path = open_with("- [ ] a\n- [ ] b\n", { sort_pending_first = true })
  press("<CR>")
  eq(vim.inspect(lines()), vim.inspect({ "[ ] b", "[x] a" }))
  eq(cursor_line(), 2)
  eq(read_file(path), "- [ ] b\n- [x] a\n")
  os.remove(path)
end)

check("reload keymap picks up external changes and clears undo", function()
  local path = open_with("- [ ] old\n")
  press("d")
  if vim.uv and vim.uv.sleep then
    vim.uv.sleep(5)
  end
  write_file(path, "- [x] external\n")
  press("R")
  eq(vim.inspect(lines()), vim.inspect({ "[x] external" }))
  assert_true(last_notification():match("reloaded"))
  notifications = {}
  press("u")
  assert_true(last_notification():match("nothing to undo"))
  os.remove(path)
end)

check("refocusing UI keeps undo unless disk changed", function()
  local path = open_with("- [ ] one\n- [ ] two\n")
  press("d")
  eq(vim.inspect(lines()), vim.inspect({ "[ ] two" }))
  ui.open(todo.get_instance())
  press("u")
  eq(vim.inspect(lines()), vim.inspect({ "[ ] one", "[ ] two" }))

  press("d")
  if vim.uv and vim.uv.sleep then
    vim.uv.sleep(5)
  end
  write_file(path, "- [ ] external\n")
  ui.open(todo.get_instance())
  eq(vim.inspect(lines()), vim.inspect({ "[ ] external" }))
  eq(#todo.get_instance().items, 1)
  notifications = {}
  press("u")
  assert_true(last_notification():match("nothing to undo"))
  os.remove(path)
end)

check("save conflict is reported and UI still renders", function()
  local path = open_with("- [ ] local\n")
  write_file(path, "- [ ] external\n")
  notifications = {}
  press("<CR>")
  eq(lines()[1], "[x] local")
  local last = notifications[#notifications]
  assert_true(last ~= nil, "expected conflict notification")
  assert_true(last.message:match("changed on disk"))
  eq(last.level, vim.log.levels.ERROR)
  eq(read_file(path), "- [ ] external\n")
  press("R")
  eq(lines()[1], "[ ] external")
  os.remove(path)
end)

check("close keymaps close window and reopening works", function()
  local path = open_with("- [ ] one\n")
  press("q")
  eq(vim.api.nvim_win_is_valid(active_ui.win), false)
  active_ui = ui.open(todo.get_instance())
  eq(vim.api.nvim_win_is_valid(active_ui.win), true)
  press("<Esc>")
  eq(vim.api.nvim_win_is_valid(active_ui.win), false)
  active_ui = nil
  os.remove(path)
end)

check("keymaps can be disabled or remapped per action", function()
  local path = open_with("- [ ] one\n", { keymaps = false })
  eq(#vim.api.nvim_buf_get_keymap(active_ui.buf, "n"), 0)
  os.remove(path)

  path = open_with("- [ ] one\n", { keymaps = { delete = "x", add = false } })
  local keys = {}
  for _, map in ipairs(vim.api.nvim_buf_get_keymap(active_ui.buf, "n")) do
    keys[map.lhs] = true
  end
  assert_true(keys.x, "expected custom delete keymap")
  assert_true(not keys.a, "expected add keymap to be disabled")
  assert_true(keys.u, "expected default undo keymap to remain")
  press("x")
  eq(vim.inspect(lines()), vim.inspect({ "  (empty)" }))
  os.remove(path)
end)

check("UI save failure notifies and still renders changes", function()
  close_active()
  local blocker = os.tmpname()
  write_file(blocker, "file")
  todo.setup({ file = blocker .. "/todo.txt" })
  reset_io()
  active_ui = ui.open(todo.get_instance())
  queue_input("unsaved")
  press("a")
  eq(vim.inspect(lines()), vim.inspect({ "[ ] unsaved" }))
  local last = notifications[#notifications]
  assert_true(last ~= nil, "expected save error notification")
  eq(last.level, vim.log.levels.ERROR)
  close_active()
  os.remove(blocker)
end)

check("health check runs without errors", function()
  local path = open_with("- [ ] one\n")
  close_active()
  local ok = pcall(function()
    vim.cmd("checkhealth todo")
  end)
  assert_true(ok, "checkhealth todo failed")
  os.remove(path)
end)

close_active()
print(string.format("%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
