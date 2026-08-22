if vim == nil then
  return
end

local todo = require("todo")

vim.api.nvim_create_user_command("Todo", function()
  require("todo.ui").open(todo.get_instance())
end, { desc = "Open the todo list window" })

vim.api.nvim_create_user_command("TodoAdd", function(args)
  local list = todo.get_instance()
  local text = vim.trim(args.args)
  if text == "" then
    vim.ui.input({ prompt = "New todo: " }, function(input)
      if input and input ~= "" then
        list:add(input)
        list:save()
      end
    end)
  else
    list:add(text)
    list:save()
  end
end, { nargs = "?", desc = "Add a todo item" })

vim.api.nvim_create_user_command("TodoClearDone", function()
  local list = todo.get_instance()
  list:clear_done()
  list:save()
end, { desc = "Remove completed todo items" })
