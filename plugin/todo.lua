if vim == nil then
  return
end

local todo = require("todo")

local function notify_error(message)
  vim.notify("Todo: " .. tostring(message), vim.log.levels.ERROR)
end

local function save_list(list)
  local ok, err = list:save()
  if not ok then
    notify_error(err)
  end
  return ok
end

local function add_text(list, text)
  local item, err = list:add(text)
  if not item then
    notify_error(err)
    return nil
  end
  save_list(list)
  return item
end

vim.api.nvim_create_user_command("Todo", function()
  require("todo.ui").open(todo.get_instance())
end, { desc = "Open the todo list window" })

vim.api.nvim_create_user_command("TodoAdd", function(args)
  local list = todo.get_instance()
  local text = vim.trim(args.args)
  if text == "" then
    vim.ui.input({ prompt = "New todo: " }, function(input)
      if input then
        local trimmed = vim.trim(input)
        if trimmed ~= "" then
          add_text(list, trimmed)
        end
      end
    end)
  else
    add_text(list, text)
  end
end, { nargs = "*", desc = "Add a todo item" })

vim.api.nvim_create_user_command("TodoClearDone", function()
  local list = todo.get_instance()
  local removed = list:clear_done()
  if removed == 0 then
    vim.notify("Todo: no completed todos", vim.log.levels.INFO)
    return
  end
  if save_list(list) then
    vim.notify(
      string.format("Todo: removed %d completed", removed),
      vim.log.levels.INFO
    )
  end
end, { desc = "Remove completed todo items" })

vim.api.nvim_create_user_command("TodoSort", function()
  local list = todo.get_instance()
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
    vim.notify("Todo: already sorted", vim.log.levels.INFO)
    return
  end
  list:sort_pending_first()
  if save_list(list) then
    vim.notify("Todo: sorted pending first", vim.log.levels.INFO)
  end
end, { desc = "Sort pending todos before completed ones" })

vim.api.nvim_create_user_command("TodoReload", function()
  local list = todo.get_instance()
  local ok, err = list:reload()
  if not ok then
    notify_error(err)
    return
  end
  vim.notify("Todo: reloaded from disk", vim.log.levels.INFO)
end, { desc = "Reload todos from disk" })
