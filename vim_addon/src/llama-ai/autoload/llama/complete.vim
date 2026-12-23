" llama#complete#... — асинхронное автодополнение через popup.
" Работает без +terminal и без python: SSE через curl + job_start.

let s:st = {'active': 0, 'done': 0, 'text': '', 'popup': 0, 'bufnr': 0,
      \ 'lnum': 0, 'col': 0, 'prefix': '', 'req': 0}
let s:pending = 0

function! s:strip(text) abort
  let t = a:text
  if t =~# '```'
    let start = match(t, '```[^\n]*\n')
    if start >= 0
      let t = strpart(t, start)
      let t = substitute(t, '^```[^\n]*\n', '', '')
      let t = substitute(t, '\n\s*```\s*$', '', '')
    endif
  endif
  let t = substitute(t, '^\s*\n\+', '', '')
  let t = substitute(t, '\n\+$', '', '')
  return t
endfunction

function! s:display_lines(text) abort
  let lines = split(a:text, "\n", 1)
  if len(lines) > 10
    let lines = ['…'] + lines[-10:]
  endif
  let maxw = max([20, min([110, &columns - 6])])
  call map(lines, 'strpart(v:val, 0, maxw)')
  return lines
endfunction

function! s:close_popup() abort
  if s:st.popup > 0 && !empty(popup_getpos(s:st.popup))
    call popup_close(s:st.popup)
  endif
  let s:st.popup = 0
endfunction

function! s:update_popup() abort
  if s:st.popup > 0 && !empty(popup_getpos(s:st.popup))
    let lines = s:display_lines(s:st.text)
    if empty(lines)
      let lines = ['…']
    endif
    call popup_settext(s:st.popup, lines)
  endif
endfunction

function! s:on_delta(text) abort
  let s:st.text .= a:text
  call s:update_popup()
endfunction

function! s:on_done(text, usage) abort
  let s:st.text = s:strip(a:text)
  let s:st.done = 1
  if empty(s:st.text)
    call s:close_popup()
    call llama#msg('llama: модель не предложила продолжение')
    return
  endif
  call s:update_popup()
  if s:st.popup > 0 && !empty(popup_getpos(s:st.popup))
    call popup_settext(s:st.popup, ['<C-l> — принять'] + s:display_lines(s:st.text))
  endif
  if get(g:, 'llama_complete_auto_accept', 0)
    let g:llama_complete_auto_accept = 0
    call llama#complete#accept()
    return
  endif
  call llama#msg('llama: дополнение готово — <C-l> принять')
endfunction

function! s:on_error(msg) abort
  call s:close_popup()
  let s:st.active = 0
  let s:st.done = 0
  let s:st.text = ''
  let g:llama_complete_auto_accept = 0
  call llama#err('llama complete: ' . a:msg)
endfunction

function! s:after_server() abort
  let s:pending = 0
  call llama#complete#trigger()
endfunction

function! s:after_server_fail(msg) abort
  let s:pending = 0
  call llama#err('llama complete: ' . a:msg)
endfunction

function! llama#complete#trigger() abort
  if !get(g:, 'llama_complete_enabled', 1)
    return
  endif
  if s:st.active && !s:st.done
    call llama#msg('llama: дополнение ещё генерируется...')
    return
  endif
  if !llama#server#health()
    if !s:pending
      let s:pending = 1
      call llama#msg('llama: запускаю сервер, дополнение будет после готовности…')
      call llama#server#ensure(function('s:after_server'),
            \ function('s:after_server_fail'))
    endif
    return
  endif
  call s:close_popup()
  let lnum = line('.')
  let line = getline(lnum)
  let col = col('.')
  " В normal mode курсор стоит на последнем символе. Для :LlamaComplete
  " дополняем строку целиком, то есть вставляем после её конца.
  if mode() !~# '^[iR]' && col == col('$') - 1 && !empty(line)
    let col = col('$')
  endif
  let before = strpart(line, 0, col - 1)
  let after = strpart(line, col - 1)

  let start = max([1, lnum - 55])
  let ctx = getline(start, lnum)
  let ctx[-1] = before . '<|CURSOR|>' . after
  if lnum < line('$')
    let ctx += getline(lnum + 1, min([line('$'), lnum + 6]))
  endif
  let context = join(ctx, "\n")
  if len(context) > 6000
    let context = strpart(context, len(context) - 6000)
  endif

  let s:st = {'active': 1, 'done': 0, 'text': '', 'popup': 0, 'bufnr': bufnr('%'),
        \ 'lnum': lnum, 'col': col, 'prefix': before, 'req': 0}

  try
    let s:st.popup = popup_atcursor(['… генерация'], {
          \ 'pos': 'botleft',
          \ 'border': [1, 1, 1, 1],
          \ 'padding': [0, 1, 0, 1],
          \ 'maxheight': 13,
          \ 'maxwidth': max([30, min([112, &columns - 6])]),
          \ 'highlight': 'Pmenu',
          \ 'moved': 'any',
          \ 'close': 'click',
          \ })
  catch
    let s:st.popup = 0
  endtry

  let sys = llama#cfg().system . "\nТы дополняешь код в редакторе. Верни ТОЛЬКО продолжение в позиции <|CURSOR|> (1–6 строк), без повторения уже написанного, без markdown и без пояснений."
  let msgs = [
        \ {'role': 'system', 'content': sys},
        \ {'role': 'user', 'content': "Файл: " . expand('%:p') . "\nТип: " . &filetype . "\n\n" . context},
        \ ]
  let s:st.req = llama#http#chat(msgs, {
        \ 'max_tokens': get(g:, 'llama_complete_tokens', 100),
        \ 'temperature': 0.05,
        \ 'on_delta': function('s:on_delta'),
        \ 'on_done': function('s:on_done'),
        \ 'on_error': function('s:on_error'),
        \ })
endfunction

" Убирает повтор уже написанного: модель часто начинает ответ с последнего
" слова или хвоста строки, особенно после «return», «else», открытой скобки.
function! s:dedup_prefix(prefix, text) abort
  let text = a:text
  if len(a:prefix) < 3 || empty(text)
    return text
  endif
  " 1) Ответ начинается с хвоста префикса (с точностью до ведущих пробелов).
  let t = substitute(text, '^\s*', '', '')
  let k = min([len(a:prefix), len(t)])
  while k >= 3
    if strpart(a:prefix, len(a:prefix) - k) ==# strpart(t, 0, k)
      return strpart(t, k)
    endif
    let k -= 1
  endwhile
  " 2) Ответ повторяет последнее слово префикса с другим отступом.
  let pw = matchstr(a:prefix, '\S\+$')
  let aw = matchstr(t, '^\S\+')
  if len(pw) >= 3 && pw ==# aw
    return strpart(t, len(aw))
  endif
  return text
endfunction

function! llama#complete#accept() abort
  if !s:st.active || !s:st.done || empty(s:st.text)
    return 0
  endif
  if s:st.bufnr != bufnr('%') || s:st.lnum != line('.')
    call llama#msg('llama: позиция изменилась, дополнение отменено')
    call llama#complete#cancel()
    return 0
  endif
  if strpart(getline('.'), 0, s:st.col - 1) !=# s:st.prefix
    call llama#msg('llama: текст изменился, дополнение отменено')
    call llama#complete#cancel()
    return 0
  endif

  let text = s:st.text
  let cur = getline(s:st.lnum)
  let after = strpart(cur, s:st.col - 1)
  " Если модель повторила остаток строки — не дублируем.
  if !empty(after) && stridx(text, after) == 0
    let text = strpart(text, len(after))
  endif
  " Если модель повторила уже написанное в начале строки — не дублируем.
  let text = s:dedup_prefix(s:st.prefix, text)
  if empty(text)
    call llama#complete#cancel()
    return 0
  endif

  call s:close_popup()
  let ins = split(text, "\n", 1)
  let first = s:st.prefix . ins[0]
  call setline(s:st.lnum, first . (len(ins) == 1 ? after : ''))
  if len(ins) > 1
    let rest = ins[1:]
    let rest[-1] = rest[-1] . after
    call append(s:st.lnum, rest)
    call cursor(s:st.lnum + len(rest), len(rest[-1]) - len(after) + 1)
  else
    call cursor(s:st.lnum, len(first) + 1)
  endif
  let s:st.active = 0
  let s:st.done = 0
  let s:st.text = ''
  if mode() !~# '^i'
    startinsert!
  endif
  return 1
endfunction

function! llama#complete#trigger_or_accept() abort
  if s:st.active && s:st.done
    call llama#complete#accept()
  elseif s:st.active && !s:st.done
    call llama#msg('llama: дополнение ещё генерируется...')
  else
    call llama#complete#trigger()
  endif
endfunction

function! llama#complete#cancel() abort
  call s:close_popup()
  if s:st.req
    call llama#http#cancel(s:st.req)
  endif
  let g:llama_complete_auto_accept = 0
  let s:st = {'active': 0, 'done': 0, 'text': '', 'popup': 0, 'bufnr': 0,
        \ 'lnum': 0, 'col': 0, 'prefix': '', 'req': 0}
endfunction

" Для :LlamaComplete в normal mode: сгенерировать и сразу вставить.
function! llama#complete#insert_now() abort
  let g:llama_complete_auto_accept = 1
  if mode() =~# '^[iR]'
    call llama#complete#trigger()
  else
    " Из normal mode нет позиции вставки: переходим в insert в конце строки
    " и только затем запрашиваем продолжение.
    call cursor(line('.'), max([1, col('$') - 1]))
    startinsert!
    call llama#complete#trigger()
  endif
endfunction
