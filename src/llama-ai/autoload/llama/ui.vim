" llama#ui#... — буферы, панели, попапы. Никакой сети.

let s:bufs = {}

function! s:defaults() abort
  setlocal buftype=nofile
  setlocal bufhidden=hide
  setlocal noswapfile
  setlocal nobuflisted
  setlocal nonumber
  setlocal norelativenumber
  setlocal nolist
  setlocal signcolumn=no
  setlocal colorcolumn=
  setlocal wrap
  setlocal linebreak
  setlocal breakindent
  setlocal modifiable
  setlocal noreadonly
  setlocal nospell
endfunction

function! llama#ui#buf(name) abort
  if has_key(s:bufs, a:name) && bufexists(s:bufs[a:name])
    return s:bufs[a:name]
  endif
  return -1
endfunction

function! llama#ui#open(name, where, size) abort
  let b = llama#ui#buf(a:name)
  if b != -1
    let win = bufwinid(b)
    if win != -1
      call win_gotoid(win)
    else
      if a:where =~# 'vertical'
        execute 'vertical botright split'
        execute 'vertical resize ' . a:size
      else
        execute a:where . ' ' . a:size . 'split'
      endif
      execute 'buffer ' . b
    endif
    return b
  endif

  if a:where =~# 'vertical'
    execute 'vertical botright new'
    execute 'vertical resize ' . a:size
  else
    execute a:where . ' ' . a:size . 'new'
  endif
  call s:defaults()
  execute 'file ' . fnameescape(a:name)
  let b = bufnr('%')
  let s:bufs[a:name] = b
  if a:where =~# 'vertical'
    setlocal winfixwidth
  else
    setlocal winfixheight
  endif
  return b
endfunction

function! llama#ui#focus_buf(b) abort
  if !bufexists(a:b)
    return 0
  endif
  let win = bufwinid(a:b)
  if win != -1
    call win_gotoid(win)
  else
    execute 'buffer ' . a:b
  endif
  return 1
endfunction

function! llama#ui#clear(b) abort
  if !bufexists(a:b)
    return
  endif
  call setbufvar(a:b, '&modifiable', 1)
  call deletebufline(a:b, 1, '$')
  call setbufline(a:b, 1, '')
endfunction

function! llama#ui#set_lines(b, lines) abort
  call llama#ui#clear(a:b)
  if empty(a:lines)
    return
  endif
  call setbufline(a:b, 1, a:lines[0])
  if len(a:lines) > 1
    call appendbufline(a:b, 1, a:lines[1:])
  endif
  call setbufvar(a:b, '&modified', 0)
endfunction

function! llama#ui#show_text(title, lines) abort
  let b = llama#ui#open('llama://output', 'botright', get(g:, 'llama_output_height', 16))
  let head = [
        \ '# ' . a:title,
        \ '',
        \ '<!-- ' . strftime('%Y-%m-%d %H:%M:%S') . ' · ' . expand('%:p') . ' -->',
        \ '',
        \ ]
  call llama#ui#set_lines(b, head + a:lines)
  call setbufvar(b, '&filetype', 'markdown')
  call setbufvar(b, '&modified', 0)
  return b
endfunction

function! llama#ui#open_output(title) abort
  let b = llama#ui#open('llama://output', 'botright', get(g:, 'llama_output_height', 16))
  call llama#ui#set_lines(b, ['# ' . a:title, '', ''])
  call setbufvar(b, '&filetype', 'markdown')
  return b
endfunction

" Добавляет текст в буфер, корректно обрабатывая переводы строк.
" Используется потоковым SSE-клиентом.
function! llama#ui#append(b, text) abort
  if !bufexists(a:b) || empty(a:text)
    return
  endif
  let info = getbufinfo(a:b)
  if empty(info)
    return
  endif
  let n = info[0].linecount
  let lines = split(a:text, "\n", 1)
  if empty(lines)
    return
  endif
  let last = getbufline(a:b, n)
  let last = empty(last) ? '' : last[0]
  call setbufline(a:b, n, last . lines[0])
  if len(lines) > 1
    call appendbufline(a:b, n, lines[1:])
  endif
  " Если буфер показан в текущем окне и курсор был в конце — следовать за выводом.
  if bufnr('%') == a:b && line('.') >= n - 1
    call cursor(line('$'), 1)
  endif
endfunction

function! llama#ui#finish(b, footer) abort
  if !bufexists(a:b)
    return
  endif
  call llama#ui#append(a:b, "\n\n")
  if !empty(a:footer)
    call llama#ui#append(a:b, '---' . "\n" . '*' . a:footer . '*' . "\n")
  endif
  call setbufvar(a:b, '&modified', 0)
endfunction

function! llama#ui#show_diff(old, new, title) abort
  let f1 = tempname()
  let f2 = tempname()
  call writefile(a:old, f1)
  call writefile(a:new, f2)
  let out = system('diff -u --label old --label new ' . shellescape(f1) . ' ' . shellescape(f2))
  call delete(f1)
  call delete(f2)
  let lines = empty(out) ? ['Изменений нет.'] : split(out, "\n")
  return llama#ui#show_text(a:title, lines)
endfunction

function! llama#ui#pick(title, items, Callback) abort
  if exists('*popup_menu')
    call popup_menu(a:items, {
          \ 'title': ' ' . a:title . ' ',
          \ 'callback': a:Callback,
          \ 'pos': 'center',
          \ 'border': [],
          \ 'padding': [0, 1, 0, 1],
          \ 'maxheight': min([len(a:items) + 2, 20]),
          \ })
    return
  endif
  let n = inputlist([a:title] + map(copy(a:items), 'v:key + 1 . ". " . v:val'))
  if n > 0 && n <= len(a:items)
    call a:Callback(0, n)
  endif
endfunction
