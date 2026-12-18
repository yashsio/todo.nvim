if exists("b:current_syntax")
  finish
endif

syntax match todoDone /^\s*-\s*\[[xX]\].*$/
syntax match todoPending /^\s*-\s*\[\s\]/
syntax match todoHeading /^\s*#.*$/

highlight default link todoDone Comment
highlight default link todoPending DiagnosticInfo
highlight default link todoHeading Title

let b:current_syntax = "todo"
