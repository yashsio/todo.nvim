local api = vim.api

local M = {}

local function open_float(bufnr)
  local width = math.min(64, math.floor(vim.o.columns * 0.6))
  local height = 15
  return api.nvim_open_win(bufnr, true, {
    relative = "editor",
    row = math.floor((vim.o.lines - height) / 2),
    col = math.floor((vim.o.columns - width) / 2),
    width = width,
    height = height,
    style = "minimal",
    border = "rounded",
    title = " todo ",
    title_pos = "center",
  })
end

function M.open(list)
  list = list or require("todo").get_instance()

  local buf = api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  local win = open_float(buf)
  local line_map = {}

  local function max_mapped_line()
    local last = 0
    for lnum in pairs(line_map) do
      if lnum > last then
        last = lnum
      end
    end
    return last
  end

  local function render()
    if not api.nvim_buf_is_valid(buf) or not api.nvim_win_is_valid(win) then
      return
    end
    local lines = {}
    line_map = {}
    local stats = list:count()
    lines[#lines + 1] = string.format(" %d pending / %d done", stats.pending, stats.done)
    for i, item in ipairs(list.items) do
      lines[#lines + 1] = string.format(" [%s] %s", item.done and "x" or " ", item.text)
      line_map[#lines] = i
    end
    if stats.total == 0 then
      lines[#lines + 1] = "   (empty - press a to add one)"
    end
    vim.bo[buf].modifiable = true
    api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.bo[buf].modifiable = false
    vim.bo[buf].modified = false
  end

  local function cursor_index()
    return line_map[api.nvim_win_get_cursor(win)[1]]
  end

  local function place_cursor(lnum)
    pcall(api.nvim_win_set_cursor, win, { lnum, 0 })
  end

  local function toggle()
    local idx = cursor_index()
    if idx and list:toggle(idx) then
      list:save()
      render()
    end
  end

  local function remove_current()
    local idx = cursor_index()
    if not idx then
      return
    end
    local lnum = api.nvim_win_get_cursor(win)[1]
    list:remove(idx)
    list:save()
    render()
    place_cursor(math.min(lnum, max_mapped_line()))
  end

  local function add_current()
    vim.ui.input({ prompt = " new todo: " }, function(text)
      if not text or text == "" then
        return
      end
      list:add(text)
      list:save()
      render()
      place_cursor(max_mapped_line())
    end)
  end

  local function clear_done()
    if list:clear_done() > 0 then
      list:save()
      render()
    end
  end

  local function close()
    if api.nvim_win_is_valid(win) then
      api.nvim_win_close(win, true)
    end
  end

  local map_opts = { buffer = buf, silent = true, nowait = true }
  vim.keymap.set("n", "<CR>", toggle, map_opts)
  vim.keymap.set("n", "d", remove_current, map_opts)
  vim.keymap.set("n", "a", add_current, map_opts)
  vim.keymap.set("n", "C", clear_done, map_opts)
  vim.keymap.set("n", "q", close, map_opts)

  render()
  place_cursor(2)

  return { buf = buf, win = win }
end

return M
