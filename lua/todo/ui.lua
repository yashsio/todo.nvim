local api = vim.api

local M = {}

local ns = api.nvim_create_namespace("todo")

local MAX_UNDO = 100

local ACTION_LABELS = {
  toggle = "toggle done",
  delete = "delete todo",
  add = "add todo",
  edit = "edit todo",
  clear_done = "clear completed",
  undo = "undo",
  move_up = "move up",
  move_down = "move down",
  sort = "sort pending first",
  reload = "reload from disk",
  close = "close",
  help = "help",
}

local ACTION_ORDER = {
  "toggle",
  "add",
  "edit",
  "delete",
  "clear_done",
  "undo",
  "move_up",
  "move_down",
  "sort",
  "reload",
  "help",
  "close",
}

local ui_state = nil

api.nvim_set_hl(0, "TodoPending", { link = "DiagnosticInfo", default = true })
api.nvim_set_hl(0, "TodoDone", { link = "Comment", default = true })
api.nvim_set_hl(0, "TodoDoneMark", { link = "DiagnosticOk", default = true })
api.nvim_set_hl(0, "TodoEmpty", { link = "Comment", default = true })

local function notify(message, level)
  vim.notify("Todo: " .. tostring(message), level or vim.log.levels.INFO)
end

local function find_index(list, item)
  for i, candidate in ipairs(list.items) do
    if candidate == item then
      return i
    end
  end
  return nil
end

local function normalize_keys(raw)
  local keys = {}
  if type(raw) ~= "table" then
    return keys
  end
  for action, value in pairs(raw) do
    local list = {}
    if type(value) == "string" then
      if value ~= "" then
        list[1] = value
      end
    elseif type(value) == "table" then
      for _, key in ipairs(value) do
        if type(key) == "string" and key ~= "" then
          list[#list + 1] = key
        end
      end
    end
    if #list > 0 then
      keys[action] = list
    end
  end
  return keys
end

local function geometry(list, config)
  local window = config.window or {}
  local stats = list:count()
  local needed = math.max(1, #list.items)
  local available_height = math.max(1, vim.o.lines - 4)
  local max_height = math.max(1, math.min(window.height or 15, available_height))
  local height = math.min(math.max(3, needed), max_height)
  if height < 1 then
    height = 1
  end
  local available_width = math.max(1, vim.o.columns - 4)
  local preferred_width = window.width or 64
  local responsive_width = math.max(20, math.floor(vim.o.columns * 0.8))
  local width = math.min(preferred_width, responsive_width, available_width)
  if width < 1 then
    width = 1
  end
  local row = math.max(0, math.floor((vim.o.lines - height) / 2))
  row = math.min(row, math.max(0, vim.o.lines - height - 2))
  local col = math.max(0, math.floor((vim.o.columns - width) / 2))
  col = math.min(col, math.max(0, vim.o.columns - width - 2))
  local base_title = window.title or "Todo"
  local title = string.format(
    " %s | %d pending / %d done ",
    base_title,
    stats.pending,
    stats.done
  )
  return {
    relative = "editor",
    row = row,
    col = col,
    width = width,
    height = height,
    style = "minimal",
    border = window.border or "rounded",
    title = title,
    title_pos = "center",
  }
end

local function apply_window_options(win)
  vim.wo[win].wrap = false
  vim.wo[win].cursorline = true
  vim.wo[win].scrolloff = 2
  vim.wo[win].signcolumn = "no"
  vim.wo[win].number = false
  vim.wo[win].relativenumber = false
  vim.wo[win].foldcolumn = "0"
end

local function buffer_lines(list, keys)
  local lines = {}
  if #list.items == 0 then
    local hint = "(empty"
    local add_key = keys.add and keys.add[1]
    if add_key then
      hint = hint .. " - press " .. add_key .. " to add one"
    end
    lines[1] = "  " .. hint .. ")"
    return lines
  end
  for i, item in ipairs(list.items) do
    lines[i] = string.format("[%s] %s", item.done and "x" or " ", item.text)
  end
  return lines
end

function M.open(list)
  list = list or require("todo").get_instance()
  local todo = require("todo")
  local config = todo.get_config()

  if ui_state then
    if api.nvim_win_is_valid(ui_state.win) then
      if ui_state.list == list then
        if
          not list:is_dirty()
          and list.file
          and list:is_disk_changed()
          and list:reload()
        then
          ui_state.clear_undo()
        end
        api.nvim_set_current_win(ui_state.win)
        ui_state.render()
        ui_state.place_cursor()
        return { buf = ui_state.buf, win = ui_state.win }
      end
      api.nvim_win_close(ui_state.win, true)
    end
    ui_state = nil
  end

  if not list:is_dirty() and list.file then
    list:reload()
  end

  local keys = normalize_keys(config.keymaps)
  local undo_stack = {}

  local buf = api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].undolevels = -1

  local geom = geometry(list, config)
  local win = api.nvim_open_win(buf, true, geom)
  apply_window_options(win)

  local function render()
    if not api.nvim_buf_is_valid(buf) or not api.nvim_win_is_valid(win) then
      return
    end
    local lines = buffer_lines(list, keys)
    vim.bo[buf].modifiable = true
    api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.bo[buf].modifiable = false
    vim.bo[buf].modified = false
    api.nvim_buf_clear_namespace(buf, ns, 0, -1)
    if #list.items == 0 then
      api.nvim_buf_set_extmark(buf, ns, 0, 0, {
        end_col = #lines[1],
        hl_group = "TodoEmpty",
      })
    else
      for i, item in ipairs(list.items) do
        local line = i - 1
        if item.done then
          api.nvim_buf_set_extmark(buf, ns, line, 0, {
            end_col = #lines[i],
            hl_group = "TodoDone",
          })
          api.nvim_buf_set_extmark(buf, ns, line, 0, {
            end_col = 3,
            hl_group = "TodoDoneMark",
            priority = 200,
          })
        else
          api.nvim_buf_set_extmark(buf, ns, line, 0, {
            end_col = 3,
            hl_group = "TodoPending",
            priority = 200,
          })
        end
      end
    end
    pcall(api.nvim_win_set_config, win, geometry(list, config))
    apply_window_options(win)
  end

  local function line_count()
    if not api.nvim_buf_is_valid(buf) then
      return 1
    end
    return math.max(1, api.nvim_buf_line_count(buf))
  end

  local function place_cursor(lnum)
    if not api.nvim_win_is_valid(win) or not api.nvim_buf_is_valid(buf) then
      return
    end
    if lnum == nil then
      lnum = api.nvim_win_get_cursor(win)[1]
    end
    lnum = math.max(1, math.min(lnum, line_count()))
    pcall(api.nvim_win_set_cursor, win, { lnum, 0 })
  end

  local function cursor_index()
    local line = api.nvim_win_get_cursor(win)[1]
    if list:get(line) then
      return line
    end
    return nil
  end

  local function push_undo(snapshot)
    undo_stack[#undo_stack + 1] = snapshot
    if #undo_stack > MAX_UNDO then
      table.remove(undo_stack, 1)
    end
  end

  local function persist_render()
    local ok = true
    if list.file then
      local save_ok, err = list:save()
      ok = save_ok == true
      if not ok then
        notify(err, vim.log.levels.ERROR)
      end
    end
    render()
    return ok
  end

  local function toggle()
    local idx = cursor_index()
    if not idx then
      return
    end
    local before = list:snapshot()
    local item, err = list:toggle(idx)
    if not item then
      notify(err, vim.log.levels.ERROR)
      return
    end
    push_undo(before)
    local target = idx
    if config.sort_pending_first then
      list:sort_pending_first()
      target = find_index(list, item) or target
    end
    persist_render()
    place_cursor(target)
  end

  local function remove_current()
    local idx = cursor_index()
    if not idx then
      return
    end
    local before = list:snapshot()
    local removed, err = list:remove(idx)
    if not removed then
      notify(err, vim.log.levels.ERROR)
      return
    end
    push_undo(before)
    persist_render()
    place_cursor(math.min(idx, line_count()))
  end

  local function add_current()
    vim.ui.input({ prompt = " New Todo: " }, function(text)
      if not text or vim.trim(text) == "" then
        return
      end
      local before = list:snapshot()
      local item, err = list:add(text)
      if not item then
        notify(err, vim.log.levels.ERROR)
        return
      end
      push_undo(before)
      if config.sort_pending_first then
        list:sort_pending_first()
      end
      persist_render()
      place_cursor(find_index(list, item) or line_count())
    end)
  end

  local function edit_current()
    local idx = cursor_index()
    if not idx then
      return
    end
    local item = list:get(idx)
    vim.ui.input({ prompt = " Edit Todo: ", default = item.text }, function(text)
      if not text then
        return
      end
      local current_idx = find_index(list, item)
      if not current_idx then
        return
      end
      if vim.trim(text) == item.text then
        return
      end
      local before = list:snapshot()
      local updated, err = list:update(current_idx, text)
      if not updated then
        notify(err, vim.log.levels.ERROR)
        return
      end
      push_undo(before)
      persist_render()
      place_cursor(current_idx)
    end)
  end

  local function move_current(delta)
    local idx = cursor_index()
    if not idx then
      return
    end
    local target = idx + delta
    if target < 1 or target > #list.items then
      return
    end
    local before = list:snapshot()
    local moved, err = list:move(idx, delta)
    if not moved then
      notify(err, vim.log.levels.ERROR)
      return
    end
    push_undo(before)
    persist_render()
    place_cursor(target)
  end

  local function clear_done()
    local lnum = api.nvim_win_get_cursor(win)[1]
    local before = list:snapshot()
    local removed = list:clear_done()
    if removed == 0 then
      notify("no completed todos")
      return
    end
    push_undo(before)
    persist_render()
    place_cursor(math.min(lnum, line_count()))
    notify(string.format("removed %d completed", removed))
  end

  local function undo()
    local snapshot = table.remove(undo_stack)
    if not snapshot then
      notify("nothing to undo")
      return
    end
    local restored, err = list:restore(snapshot)
    if not restored then
      notify(err, vim.log.levels.ERROR)
      return
    end
    persist_render()
    place_cursor()
    notify("undid last change")
  end

  local function sort()
    local needs_sort = false
    local seen_done = false
    for _, item in ipairs(list.items) do
      if item.done then
        seen_done = true
      elseif seen_done then
        needs_sort = true
        break
      end
    end
    if not needs_sort then
      notify("already sorted")
      return
    end
    local current_idx = cursor_index()
    local current_item = current_idx and list:get(current_idx)
    local before = list:snapshot()
    list:sort_pending_first()
    push_undo(before)
    persist_render()
    if current_item then
      place_cursor(find_index(list, current_item) or line_count())
    else
      place_cursor()
    end
  end

  local function reload_from_disk()
    if not list.file then
      notify("no file configured", vim.log.levels.WARN)
      return
    end
    local ok, err = list:reload()
    if not ok then
      notify(err, vim.log.levels.ERROR)
      return
    end
    undo_stack = {}
    render()
    place_cursor(1)
    notify("reloaded from disk")
  end

  local function show_help()
    local lines = {}
    for _, action in ipairs(ACTION_ORDER) do
      local action_keys = keys[action]
      if action_keys and #action_keys > 0 then
        lines[#lines + 1] = string.format(
          "%-8s %s",
          table.concat(action_keys, ", "),
          ACTION_LABELS[action] or action
        )
      end
    end
    if #lines == 0 then
      lines[1] = "no keymaps configured"
    end
    vim.notify("Todo keys:\n" .. table.concat(lines, "\n"), vim.log.levels.INFO)
  end

  local function close()
    if api.nvim_win_is_valid(win) then
      api.nvim_win_close(win, true)
    end
    if ui_state and ui_state.win == win then
      ui_state = nil
    end
  end

  local handlers = {
    toggle = toggle,
    delete = remove_current,
    add = add_current,
    edit = edit_current,
    clear_done = clear_done,
    undo = undo,
    move_up = function()
      move_current(-1)
    end,
    move_down = function()
      move_current(1)
    end,
    sort = sort,
    reload = reload_from_disk,
    close = close,
    help = show_help,
  }

  for action, action_keys in pairs(keys) do
    local handler = handlers[action]
    if handler then
      for _, lhs in ipairs(action_keys) do
        vim.keymap.set("n", lhs, handler, {
          buffer = buf,
          silent = true,
          nowait = true,
          desc = "Todo: " .. (ACTION_LABELS[action] or action),
        })
      end
    end
  end

  local state = {
    buf = buf,
    win = win,
    list = list,
    render = render,
    place_cursor = place_cursor,
    clear_undo = function()
      undo_stack = {}
    end,
  }
  ui_state = state

  local function cleanup()
    if ui_state and ui_state.win == win then
      ui_state = nil
    end
  end
  api.nvim_create_autocmd("WinClosed", {
    pattern = tostring(win),
    once = true,
    callback = cleanup,
  })
  api.nvim_create_autocmd("BufWipeout", {
    buffer = buf,
    once = true,
    callback = cleanup,
  })

  render()
  place_cursor(1)

  return { buf = buf, win = win }
end

return M
