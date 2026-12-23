" llama#chat#... — чат в отдельном буфере

function! llama#chat#system(ctx) abort
  let s = llama#cfg().system
  if !empty(a:ctx)
    let s .= "\n\n=== КОНТЕКСТ ПРОЕКТА ===\n" . a:ctx
  endif
  let s .= "\n\nЕсли нужно про проект/директорию - используй read по пути. Если read вернул список файлов - прочитай 1-2 ключевых файла и дай КРАТКИЙ ответ по существу без описания инструментов."
  return s
endfunction

function! s:build_ctx() abort
  if &buftype != '' || expand('%') =~# '^llama://' || empty(expand('%:p'))
    return ''
  endif
  try
    return llama#context#build('chat', '')
  catch
    call llama#warn('llama: контекст не собран: ' . v:exception)
    return ''
  endtry
endfunction

function! llama#chat#open() abort
  let cfg = llama#cfg()
  let width = min([get(g:, 'llama_chat_width', 92), max([50, &columns * 2 / 3])])
  let old = llama#ui#buf('llama://chat')
  if old != -1 && !empty(getbufvar(old, 'llama_chat', {}))
    let b = llama#ui#open('llama://chat', 'vertical botright', width)
    call setbufvar(b, '&filetype', 'llama-chat')
    return b
  endif
  let ctx = s:build_ctx()
  let b = llama#ui#open('llama://chat', 'vertical botright', width)
  call setbufvar(b, '&filetype', 'llama-chat')
  let st = {'history': [], 'system': llama#chat#system(ctx), 'context': ctx, 'busy': 0, 'req': 0, 'tool_calls': [], 'tool_pending': 0, 'last_text': '', 'tool_runs': 0}
  call setbufvar(b, 'llama_chat', st)
  call llama#ui#set_lines(b, [
        \ '# llama.cpp · ' . cfg.model . ' · ' . cfg.url,
        \ '',
        \ '> Контекст проекта собран: ' . len(ctx) . ' символов.',
        \ '> `<Leader>aa` — вопрос · `<Leader>aX` — отмена · `<Leader>aN` — новый чат · `q` — закрыть.',
        \ '',
        \ ])
  call setbufvar(b, '&filetype', 'llama-chat')
  return b
endfunction

function! llama#chat#focus() abort
  let b = llama#chat#open()
  let win = bufwinid(b)
  if win != -1
    call win_gotoid(win)
  endif
  return b
endfunction

function! s:trim_history(hist, maxchars) abort
  let h = copy(a:hist)
  let total = len(join(map(copy(h), 'v:val.content'), "\n"))
  while total > a:maxchars && len(h) > 2
    call remove(h, 0)
    if !empty(h) && h[0].role ==# 'assistant'
      call remove(h, 0)
    endif
    let total = len(join(map(copy(h), 'v:val.content'), "\n"))
  endwhile
  return h
endfunction

function! s:on_delta(b, text) abort
  return
endfunction

function! s:normalize_tool_calls(calls) abort
  let res = []
  for c in a:calls
    if type(c) != v:t_dict | continue | endif
    let fn = get(c, 'function', {})
    if type(fn) != v:t_dict | continue | endif
    let name = get(fn, 'name', '')
    let args = get(fn, 'arguments', '{}')
    if type(args) != v:t_string
      let args = json_encode(args)
    endif
    call add(res, {'id': get(c, 'id', 'call_' . len(res)), 'type': 'function', 'function': {'name': name, 'arguments': args}})
  endfor
  return res
endfunction

let s:tool_count = {}

function! s:extract_tool_calls_from_text(text) abort
  let calls = []
  if empty(a:text)
    return calls
  endif
  let t = a:text
  let t = substitute(t, '```json[^\n]*\n', "\n", 'g')
  let t = substitute(t, '```\n', "\n", 'g')
  let t = substitute(t, '```', "\n", 'g')
  let seen = {}
  let idx = 0
  while 1
    let s = match(t, '{"\s*name"\s*:', idx)
    if s < 0 | break | endif
    let depth = 0
    let i = s
    let len = strlen(t)
    while i < len
      let ch = t[i]
      if ch ==# '{'
        let depth += 1
      elseif ch ==# '}'
        let depth -= 1
        if depth == 0
          break
        endif
      endif
      let i += 1
    endwhile
    if depth != 0 | break | endif
    let snip = strpart(t, s, i - s + 1)
    try
      let j = json_decode(snip)
      if type(j) == v:t_dict
        let name = ''
        let args = '{}'
        if has_key(j, 'function') && type(j.function) == v:t_dict
          let name = get(j.function, 'name', '')
          let args = get(j.function, 'arguments', '{}')
        elseif has_key(j, 'name')
          let name = j.name
          let args = get(j, 'arguments', get(j, 'input', '{}'))
        endif
        if type(args) != v:t_string | let args = json_encode(args) | endif
        if !empty(name)
          let key = name . '|' . args
          if !has_key(seen, key)
            let seen[key] = 1
            call add(calls, {'id': 'auto_' . len(calls), 'type': 'function', 'function': {'name': name, 'arguments': args}})
          endif
        endif
      endif
    catch
    endtry
    let idx = i + 1
    if len(calls) >= 2 | break | endif
  endwhile
  return calls
endfunction

function! s:tool_loop(b) abort
  let st = getbufvar(a:b, 'llama_chat', {})
  if empty(st) || !get(st, 'tool_pending', 0)
    return
  endif
  let calls = get(st, 'tool_calls', [])
  if empty(calls)
    let st.tool_pending = 0
    let st.tool_calls = []
    call setbufvar(a:b, 'llama_chat', st)
    call s:send(a:b)
    return
  endif
  let st.tool_pending = 0
  call setbufvar(a:b, 'llama_chat', st)
  let tools_calls = s:normalize_tool_calls(calls)
  if empty(tools_calls)
    call s:send(a:b)
    return
  endif
  if !exists('s:tool_count') | let s:tool_count = {} | endif
  let runs = get(st, 'tool_runs', 0) + 1
  if runs > 4
    call llama#ui#append(a:b, "\n> [stop]\n")
    let st.busy = 0
    let st.req = 0
    let st.tool_calls = []
    let st.tool_runs = 0
    let st.last_text = ''
    call setbufvar(a:b, 'llama_chat', st)
    return
  endif
  let st.tool_runs = runs
  for tc in tools_calls
    let key = a:b . ':' . tc.function.name . ':' . tc.function.arguments
    let s:tool_count[key] = get(s:tool_count, key, 0) + 1
    if s:tool_count[key] > 2
      call llama#ui#append(a:b, "\n> [stop]\n")
      let st.busy = 0
      let st.req = 0
      let st.tool_calls = []
      let st.tool_runs = 0
      let st.last_text = ''
      call setbufvar(a:b, 'llama_chat', st)
      return
    endif
  endfor
  let content = get(st, 'last_text', '')
  call add(st.history, {'role': 'assistant', 'content': content ==# '' ? '' : content})
  call setbufvar(a:b, 'llama_chat', st)
  for tc in tools_calls
    let tname = tc.function.name
    try
      let targs = json_decode(tc.function.arguments)
    catch
      let targs = {}
    endtry
    call llama#ui#append(a:b, "> [tool:" . tname . "]\n")
    let res = llama#tools#call(tname, targs)
    call add(st.history, {'role': 'user', 'content': (type(res) == v:t_string ? res : string(res))})
    call setbufvar(a:b, 'llama_chat', st)
  endfor
  let st.busy = 1
  let st.tool_calls = []
  let st.last_text = ''
  call setbufvar(a:b, 'llama_chat', st)
  call s:send(a:b)
endfunction

function! s:on_done(b, text, usage, ...) abort
  let st = getbufvar(a:b, 'llama_chat', {})
  if empty(st)
    return
  endif
  let calls = a:0 ? a:1 : []
  let txt = a:text
  if llama#tools#enabled() && empty(calls)
    let calls = s:extract_tool_calls_from_text(txt)
    if !empty(calls)
      let txt = substitute(txt, '{"\s*name"\s*:.\{-}\ze}', '', 'g')
      let txt = substitute(txt, '```.\{-}```', '', 'g')
    endif
  endif
  if !empty(calls) && llama#tools#enabled()
    let st.busy = 0
    let st.req = 0
    let st.tool_calls = calls
    let st.tool_pending = 1
    let st.last_text = txt
    if !has_key(st, 'tool_runs') | let st.tool_runs = 0 | endif
    call setbufvar(a:b, 'llama_chat', st)
    if !empty(trim(txt))
      call llama#ui#append(a:b, "\n" . trim(txt) . "\n")
    endif
    call s:tool_loop(a:b)
    return
  endif
  let st.busy = 0
  let st.req = 0
  let st.tool_runs = 0
  if !empty(txt)
    call add(st.history, {'role': 'assistant', 'content': txt})
  endif
  call setbufvar(a:b, 'llama_chat', st)
  call llama#ui#append(a:b, "\n" . (empty(txt) ? '' : txt) . "\n")
  let pt = get(a:usage, 'prompt_tokens', '?')
  let ct = get(a:usage, 'completion_tokens', '?')
  call llama#msg('llama: готово (prompt ' . pt . ' / ответ ' . ct . ' токенов)')
endfunction

function! s:on_error(b, msg) abort
  let st = getbufvar(a:b, 'llama_chat', {})
  if empty(st)
    return
  endif
  let st.busy = 0
  let st.req = 0
  if !empty(st.history) && st.history[-1].role ==# 'user'
    call remove(st.history, -1)
  endif
  call setbufvar(a:b, 'llama_chat', st)
  call llama#ui#append(a:b, "\n\n> ⚠ " . a:msg . "\n")
  call llama#err('llama: ' . a:msg)
endfunction

function! s:send(b) abort
  let st = getbufvar(a:b, 'llama_chat', {})
  if empty(st) || !get(st, 'busy', 0)
    return
  endif
  let cfg = llama#cfg()
  let hist = s:trim_history(st.history, cfg.history_chars)
  let msgs = [{'role': 'system', 'content': st.system}] + hist
  let opts = {
        \ 'on_delta': function('s:on_delta', [a:b]),
        \ 'on_done': function('s:on_done', [a:b]),
        \ 'on_error': function('s:on_error', [a:b]),
        \ 'max_tokens': cfg.max_tokens,
        \ }
  if llama#tools#enabled()
    let tools = llama#tools#defs()
    if !empty(tools)
      let opts.tools = tools
    endif
  endif
  let req = llama#http#chat(msgs, opts)
  if req == 0
    let st.busy = 0
    let st.req = 0
    if !empty(st.history) && st.history[-1].role ==# 'user'
      call remove(st.history, -1)
    endif
    call setbufvar(a:b, 'llama_chat', st)
    return
  endif
  let st.req = req
  call setbufvar(a:b, 'llama_chat', st)
  call llama#msg('llama: генерация…')
endfunction

function! s:fail(b, msg) abort
  let st = getbufvar(a:b, 'llama_chat', {})
  if empty(st)
    return
  endif
  let st.busy = 0
  let st.req = 0
  if !empty(st.history) && st.history[-1].role ==# 'user'
    call remove(st.history, -1)
  endif
  call setbufvar(a:b, 'llama_chat', st)
  call llama#ui#append(a:b, "\n\n> ⚠ " . a:msg . "\n")
endfunction

function! llama#chat#ask(text) abort
  let b = llama#chat#open()
  let st = getbufvar(b, 'llama_chat', {})
  if empty(st)
    return
  endif
  if st.busy
    call llama#warn('llama: идёт генерация.')
    return
  endif
  let text = trim(a:text)
  if empty(text)
    return
  endif
  call llama#ui#append(b, "\n## Вы\n" . text . "\n\n## Ассистент\n")
  call add(st.history, {'role': 'user', 'content': text})
  let st.busy = 1
  let st.req = 0
  call setbufvar(b, 'llama_chat', st)
  call llama#server#ensure(function('s:send', [b]), function('s:fail', [b]))
endfunction

function! llama#chat#ask_prompt() abort
  let b = llama#chat#open()
  call win_gotoid(bufwinid(b))
  let text = input('llama> ')
  if !empty(trim(text))
    call llama#chat#ask(text)
  endif
endfunction

function! llama#chat#cancel() abort
  let b = llama#ui#buf('llama://chat')
  if b == -1
    call llama#http#cancel_all()
    return
  endif
  let st = getbufvar(b, 'llama_chat', {})
  if !empty(st) && get(st, 'req', 0)
    call llama#http#cancel(st.req)
  endif
  call llama#msg('llama: отмена')
endfunction

function! llama#chat#reset() abort
  let ctx = s:build_ctx()
  let b = llama#chat#open()
  if empty(ctx)
    try
      let ctx = llama#context#build('chat', '')
    catch
      let ctx = ''
    endtry
  endif
  let st = getbufvar(b, 'llama_chat', {})
  if !empty(st) && get(st, 'req', 0)
    call llama#http#cancel(st.req)
  endif
  let cfg = llama#cfg()
  let st = {'history': [], 'system': llama#chat#system(ctx), 'context': ctx, 'busy': 0, 'req': 0, 'tool_runs': 0}
  call setbufvar(b, 'llama_chat', st)
  call llama#ui#set_lines(b, [
        \ '# llama.cpp · ' . cfg.model . ' · новый чат',
        \ '',
        \ '> Контекст: ' . len(ctx) . ' символов.',
        \ '',
        \ ])
  call setbufvar(b, '&filetype', 'llama-chat')
endfunction

function! llama#chat#attach() abort
  let ctx = s:build_ctx()
  if empty(ctx)
    call llama#warn('llama: откройте обычный файл и повторите :LlamaChatAttach')
    return
  endif
  let b = llama#chat#open()
  let st = getbufvar(b, 'llama_chat', {})
  if empty(st)
    return
  endif
  let st.system .= "\n\n=== ДОПОЛНИТЕЛЬНЫЙ КОНТЕКСТ ===\n" . ctx
  call setbufvar(b, 'llama_chat', st)
  call llama#ui#append(b, "\n> Контекст текущего файла добавлен (" . len(ctx) . " символов).\n")
endfunction

function! llama#chat#ask_start(...) abort
  if a:0 && !empty(a:1)
    call llama#chat#ask(join(a:000, ' '))
  else
    call llama#chat#ask_prompt()
  endif
endfunction
