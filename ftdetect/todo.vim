if exists("g:did_todo_ftdetect")
  finish
endif
let g:did_todo_ftdetect = 1

lua << EOF
vim.filetype.add({
  pattern = {
    [".*%.todos%.txt"] = "todo",
  },
})
EOF
