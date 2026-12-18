local M = {}

function M.check()
  vim.health.start("todo.nvim")

  local config = require("todo").get_config()
  local store = require("todo.store")
  local file = store.expand(config.file)
  vim.health.info("Todo file: " .. tostring(file))

  if vim.fn.has("nvim-0.9") == 1 then
    vim.health.ok("Neovim 0.9+ detected")
  else
    vim.health.error("Todo.nvim requires Neovim 0.9 or newer")
  end

  if vim.fn.filereadable(file) == 1 then
    vim.health.ok("Todo file exists and is readable")
  else
    vim.health.warn("Todo file does not exist yet; it will be created on first save")
  end

  local dir = vim.fn.fnamemodify(file, ":h")
  if vim.fn.isdirectory(dir) == 1 then
    vim.health.ok("Parent directory exists: " .. dir)
  else
    vim.health.warn("Parent directory will be created on first save: " .. dir)
  end

  if config.keymaps == false then
    vim.health.info("Window keymaps are disabled")
  else
    vim.health.ok("Window keymaps are enabled")
  end
end

return M
