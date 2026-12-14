" syntax/llama-chat.vim — простая подсветка чата llama.vim.
" Не заменяет markdown: чат специально сделан лёгким и предсказуемым.

if exists('b:current_syntax')
  finish
endif

syn match llamaChatHeader /^# .*$/
syn match llamaChatSection /^## .*$/
syn match llamaChatQuote /^> .*$/
syn match llamaChatFooter /^\*[^*].*\*$/
syn match llamaChatRule /^---$/
syn region llamaChatCode start=/^```.*$/ end=/^```$/ keepend

hi def link llamaChatHeader Title
hi def link llamaChatSection Statement
hi def link llamaChatQuote Comment
hi def link llamaChatFooter Comment
hi def link llamaChatRule Comment
hi def link llamaChatCode String

let b:current_syntax = 'llama-chat'
