# Todo.nvim

A minimal todo list for Neovim, built on a pure-Lua core. The core has zero
dependencies and works in any Lua 5.1 interpreter; only the UI layer touches
the Neovim API.

![Preview](.github/assets/todo.png)

## Requirements

- Neovim 0.9 or newer (for floating window titles)
- No external dependencies

## Installation

Using lazy.nvim, add the following to your setup:

```lua
{
  "yashsio/todo.nvim",
  config = function()
    require("todo").setup()
  end,
}
```

`setup()` is optional if you are happy with the defaults.

## Commands

| Command          | Description                                      |
| ---------------- | ------------------------------------------------ |
| `:Todo`          | Open (or focus) the todo window                  |
| `:TodoAdd text`  | Add a todo (prompts when called bare)            |
| `:TodoClearDone` | Delete all completed todos                       |
| `:TodoSort`      | Move pending todos above completed ones          |
| `:TodoReload`    | Reload the shared list from disk                 |

## Window keymaps

Default keymaps in the todo window:

| Key          | Action                              |
| ------------ | ----------------------------------- |
| `<CR>`       | Toggle done/pending                 |
| `a`          | Prompt for a new todo               |
| `e`          | Edit the todo under the cursor      |
| `d`          | Delete the todo under the cursor    |
| `u`          | Undo the last change                |
| `J` / `K`    | Move the todo down / up             |
| `s`          | Sort pending todos first            |
| `C`          | Remove all completed todos          |
| `R`          | Reload from disk                    |
| `?`          | Show the active keymaps             |
| `q` / `<Esc>`| Close the window                    |

Every change is saved immediately. Deletes, toggles, edits, moves and clearing
completed items are undoable with `u` for the current session. The window is
a singleton: calling `:Todo` again focuses and refreshes the existing float.

## Configuration

```lua
require("todo").setup({
  -- Defaults to stdpath("data") .. "/todo.txt" on Neovim, or
  -- ~/.todos.txt in a plain Lua interpreter. If the new default file does
  -- not exist but the legacy ~/.todos.txt does, the legacy file is used.
  file = vim.fn.stdpath("data") .. "/todo.txt",

  -- Automatically keep pending todos above completed ones after toggling
  -- or adding an item (default: false).
  sort_pending_first = false,

  -- Set to false to disable all window keymaps, or override individual
  -- actions with a key string, a list of keys, or false to disable one.
  keymaps = {
    toggle = "<CR>",
    delete = "d",
    add = "a",
    edit = "e",
    clear_done = "C",
    undo = "u",
    move_up = "K",
    move_down = "J",
    sort = "s",
    reload = "R",
    close = { "q", "<Esc>" },
    help = "?",
  },

  -- Window geometry. width and height are maximums; the window shrinks to
  -- fit its contents and the current editor size.
  window = {
    width = 64,
    height = 15,
    border = "rounded", -- any nvim_open_win border value
    title = "Todo",     -- pending/done counts are appended automatically
  },
})
```

Unknown options and invalid values raise an obvious error from `setup()`.
Missing parent directories for `file` are created automatically on setup or
the first save.

## File format

Todos are stored as a simple Markdown task list:

```markdown
# My notes

- [ ] pending task
- [x] completed task
```

Non-task lines (headings, notes, blank lines), line endings (LF or CRLF), and
trailing-newline style are preserved when the list is saved. Writes are atomic
(temp file plus rename). If the file changes on disk while Neovim has an
unreloaded copy, saves report a conflict instead of overwriting it; press `R`
or run `:TodoReload` to pick up external changes.

## Lua API

```lua
local TodoList = require("todo").TodoList

local list = TodoList.new({ file = "todos.txt" })

local item = list:add("task 1") -- returns item, or nil, err
list:get(1)                     -- get item by 1-based index
list:update(1, "renamed")       -- change text (returns item, or nil, err)
list:toggle(1)                  -- flip completion state
list:remove(2)                  -- delete by index
list:move(1, 1)                 -- move item by delta (returns item, or nil, err)
list:count()                    -- { total, done, pending }
list:clear_done()               -- remove completed items, returns count
list:sort_pending_first()       -- stable sort, pending above done
list:is_dirty()                 -- true when there are unsaved mutations
list:is_disk_changed()          -- true when file mtime differs from loaded copy
list:reload()                   -- reload from disk (returns true, or nil, err)
list:save()                     -- persist atomically (returns true, or nil, err)
```

Snapshots are available for undo-style integrations:
`local snap = list:snapshot()` and `list:restore(snap)`. Snapshots include both
items and the surrounding document layout, so non-todo lines survive a restore.

`require("todo").get_instance()` returns the shared list configured via
`setup()`. `require("todo").get_config()` returns the resolved configuration,
and `require("todo").count()` returns the shared list's `{ total, done, pending }`
counts for statuslines, for example:

```lua
-- lualine.nvim section
function()
  local stats = require("todo").count()
  return string.format("%d pending", stats.pending)
end
```

## Syntax highlighting

A `todo` filetype/syntax is included for Markdown checkbox lists. Files ending
in `.todos.txt` are detected automatically. To enable it for the default file
or another path, add:

```lua
vim.filetype.add({
  pattern = { [".*/todo%.txt$"] = "todo" },
})
```

## Health check

Run `:checkhealth todo` to inspect the configured file path, parent directory,
keymap state, and Neovim version.

## Development

```sh
make test        # core tests + headless Neovim UI tests
make test-lua    # core tests with a plain Lua interpreter
make lint        # luacheck
```

The core tests run under Lua 5.1 and Neovim; the UI/command tests run in
headless Neovim. CI tests Neovim 0.9.5 and stable, plus Lua 5.1 and luacheck.

## License

MIT
