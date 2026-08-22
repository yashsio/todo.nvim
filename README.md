# Todo.nvim

A minimal todo list for Neovim, built on a pure-Lua core. The core has zero
dependencies and works in any Lua 5.1 interpreter; only the UI layer touches
the Neovim API.


![Preview](.github/assets/todo.png)


## Installation

Using lazy.nvim, add the following in init.lua or dependending on you setup:

```lua
{
  "thestaccato/todo.nvim",
  config = function()
    require("todo").setup({ file = "~/.todos.txt" })
  end,
}
```

## Commands

| Command          | Description                              |
| ---------------- | ---------------------------------------- |
| `:Todo`          | Open the todo window                     |
| `:TodoAdd text`  | Add a todo (prompts when called bare)    |
| `:TodoClearDone` | Delete all completed todos               |

## Window keymaps

| Key      | Action                       |
| -------- | ---------------------------- |
| `a`      | Prompt for a new todo        |
| `Enter`   | Toggle done/pending          |
| `d`      | Delete the todo under cursor |
| `C`      | Remove all completed todos   |
| `q`      | Close the window             |

Every change is saved immediately.

## Configuration

```lua
require("todo").setup({
  file = "~/.todos.txt", -- this is where todos are stored
})
```

## Lua API

```lua
local TodoList = require("todo").TodoList

local list = TodoList.new({ file = "todos.txt" })

list:add("tash 1")              -- returns the item
list:toggle(1)                  -- flip completion state (1-based index)
list:remove(2)                  -- delete by index
list:count()                    -- { total, done, pending }
list:clear_done()               -- remove completed items
list:sort_pending_first()       -- stable sort, pending above done
list:save()                     -- persist to file
```

`require("todo").get_instance()` returns a shared list configured via
`setup()`.
