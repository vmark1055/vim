" llama.vim — интеграция локального llama.cpp в Vim.
" C++/Oracle, без +terminal и без python. Вся сеть — только 127.0.0.1.

let s:root = expand('<sfile>:p:h:h')

let s:default_system =
      \ 'Ты — агент в Vim с инструментами. ' .
      \ 'Если нужно прочитать/найти/править файлы — сразу вызывай инструменты через tool_call. ' .
      \ 'Не описывай инструменты, не пиши примеры JSON. ' .
      \ 'Отвечай кратко по делу.'

function! llama#cfg() abort
  let url = get(g:, 'llama_server_url', 'http://127.0.0.1:8080')
  if !get(g:, 'llama_allow_remote', 0)
        \ && url !~# '^http://\(127\.0\.0\.1\|localhost\|\[::1\]\):\d\+$'
    call llama#err('llama: разрешён только localhost, получено: ' . url)
    let url = 'http://127.0.0.1:8080'
  endif
  let lang = get(g:, 'llama_lang', 'ru')
  let sys = get(g:, 'llama_system_prompt', s:default_system)
  if !empty(lang)
    let sys .= "\n" . (lang ==# 'ru'
          \ ? 'Отвечай по-русски; код, SQL и идентификаторы оставляй как есть.'
          \ : 'Answer in English; keep code, SQL and identifiers unchanged.')
  endif
  return {
        \ 'url': url,
        \ 'model': get(g:, 'llama_model', '3b'),
        \ 'timeout': get(g:, 'llama_timeout', 900),
        \ 'max_tokens': get(g:, 'llama_max_tokens', 8192),
        \ 'temperature': get(g:, 'llama_temperature', 0.2),
        \ 'context_chars': get(g:, 'llama_context_chars', 9000),
        \ 'history_chars': get(g:, 'llama_history_chars', 6000),
        \ 'system': sys,
        \ }
endfunction

function! llama#msg(text, ...) abort
  let hl = a:0 ? a:1 : ''
  if !empty(hl)
    execute 'echohl ' . hl
  endif
  echomsg a:text
  if !empty(hl)
    echohl None
  endif
endfunction

function! llama#warn(text) abort
  call llama#msg(a:text, 'WarningMsg')
endfunction

function! llama#err(text) abort
  call llama#msg(a:text, 'ErrorMsg')
endfunction

" ---------------------------------------------------------------- HTTP

function! llama#cancel() abort
  call llama#complete#cancel()
  call llama#http#cancel_all()
  let b = llama#ui#buf('llama://chat')
  if b != -1
    let st = getbufvar(b, 'llama_chat', {})
    if !empty(st)
      let st.busy = 0
      let st.req = 0
      call setbufvar(b, 'llama_chat', st)
    endif
  endif
  call llama#msg('llama: отмена')
endfunction

" ---------------------------------------------------------------- server

function! llama#start(...) abort
  if a:0 && !empty(a:1)
    let g:llama_model = a:1
  endif
  call llama#server#start_async(a:0 ? a:1 : '')
endfunction

function! llama#stop() abort
  call llama#server#stop()
endfunction

function! llama#restart(...) abort
  if a:0 && !empty(a:1)
    let g:llama_model = a:1
  endif
  call llama#server#stop()
  call llama#server#start_async(a:0 ? a:1 : '')
endfunction

function! llama#model(...) abort
  if a:0 && !empty(a:1)
    let g:llama_model = a:1
    call llama#restart(a:1)
  else
    call llama#server#status()
  endif
endfunction

" ---------------------------------------------------------------- действия

function! s:numbered(start, lines) abort
  let out = []
  let i = a:start
  for l in a:lines
    call add(out, printf('%4d| %s', i, l))
    let i += 1
  endfor
  return out
endfunction

function! s:only_code(text) abort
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

function! s:error_text() abort
  let out = []
  for e in getloclist(0) + getqflist()
    if get(e, 'bufnr', 0) == bufnr('%')
      call add(out, printf('%s:%d: %s %s',
            \ expand('%:t'), e.lnum, get(e, 'type', ''), e.text))
    endif
    if len(out) >= 12
      break
    endif
  endfor
  return out
endfunction

function! s:base_system() abort
  return llama#cfg().system
endfunction

function! s:prompt(ctx) abort
  let head = 'Файл: ' . a:ctx.path . '  (тип: ' . a:ctx.ft . ', строки '
        \ . a:ctx.l1 . '–' . a:ctx.l2 . ")\n"
  let code = join(a:ctx.lines, "\n")
  if a:ctx.kind ==# 'review'
    let code = join(s:numbered(a:ctx.l1, a:ctx.lines), "\n")
  endif
  let kind = a:ctx.kind

  if kind ==# 'explain'
    let task = 'Объясни фрагмент: назначение, ключевые решения, побочные эффекты и риски. Кратко, по-русски. Не переписывай код.'
  elseif kind ==# 'review'
    let task = 'Сделай code review. Ищи баги, UB, утечки, гонки, ошибки обработки, нарушения RAII, проблемы переносимости. Ссылайся на строки в формате path:line. Список без воды.'
  elseif kind ==# 'fix'
    let task = 'Найди и исправь ошибки. Верни ТОЛЬКО исправленный фрагмент, без markdown-ограждений и без пояснений.'
  elseif kind ==# 'refactor'
    let task = 'Отрефактори фрагмент, сохранив поведение и стиль проекта. Верни ТОЛЬКО новый код, без markdown и пояснений.'
  elseif kind ==# 'tests'
    let task = 'Напиши unit-тесты GoogleTest для этого кода. Покрой граничные случаи и ошибки. Верни ТОЛЬКО код тестов.'
  elseif kind ==# 'doc'
    let task = 'Добавь Doxygen-комментарии к функциям/классам. Верни ТОЛЬКО код фрагмента с комментариями, без markdown.'
  elseif kind ==# 'optimize'
    let task = 'Предложи оптимизацию (CPU/память/аллокации), не меняя поведение. Сначала коротко объясни, затем верни ТОЛЬКО оптимизированный код.'
  elseif kind ==# 'impact'
    let task = 'Оцени влияние изменения этого кода на проект. Учти приведённые использования (grep) и возможные побочные эффекты. Кратко, по-русски.'
  elseif kind ==# 'edit'
    let task = a:ctx.instruction . "\nВерни ТОЛЬКО новый код фрагмента, без markdown-ограждений и без пояснений."
  else
    let task = 'Помоги с этим фрагментом.'
  endif

  let prompt = head . "\n```" . a:ctx.ft . "\n" . code . "\n```\n\n"
  let cctx = get(a:ctx, 'context', '')
  if !empty(cctx)
    let prompt .= "=== КОНТЕКСТ ПРОЕКТА ===\n" . cctx . "\n\n"
  endif
  let prompt .= task
  if kind ==# 'fix'
    let errs = get(a:ctx, 'errors', [])
    if !empty(errs)
      let prompt .= "\n\nОшибки компилятора/линтера:\n" . join(errs, "\n")
    endif
  endif
  if kind ==# 'impact'
    let hits = llama#context#callers(get(a:ctx, 'word', ''))
    if !empty(hits)
      let prompt .= "\n\nИспользования:\n" . join(hits, "\n")
    endif
  endif
  return prompt
endfunction

function! s:out_delta(b, text) abort
  call llama#ui#append(a:b, a:text)
endfunction

function! s:out_done(b, text, usage) abort
  let pt = get(a:usage, 'prompt_tokens', '?')
  let ct = get(a:usage, 'completion_tokens', '?')
  call llama#ui#append(a:b, "\n")
  call llama#ui#finish(a:b, 'готово · prompt ' . pt . ' / ответ ' . ct . ' токенов')
  call llama#msg('llama: готово (prompt ' . pt . ' / ответ ' . ct . ')')
endfunction

function! s:out_error(b, msg) abort
  if bufexists(a:b)
    call llama#ui#append(a:b, "\n\n> ⚠ " . a:msg . "\n")
  endif
  call llama#err('llama: ' . a:msg)
endfunction

function! s:run_output(ctx) abort
  let prompt = s:prompt(a:ctx)
  let title = 'llama: ' . a:ctx.kind . ' · ' . fnamemodify(a:ctx.path, ':t')
        \ . ':' . a:ctx.l1 . '–' . a:ctx.l2
  let b = llama#ui#open_output(title)
  call llama#ui#append(b, '_генерация…_' . "\n\n")
  let msgs = [
        \ {'role': 'system', 'content': s:base_system()},
        \ {'role': 'user', 'content': prompt},
        \ ]
  let req = llama#http#chat(msgs, {
        \ 'on_delta': function('s:out_delta', [b]),
        \ 'on_done': function('s:out_done', [b]),
        \ 'on_error': function('s:out_error', [b]),
        \ })
  if req == 0
    return
  endif
  call llama#msg('llama: ' . a:ctx.kind . '… (:LlamaCancel — отмена)')
endfunction

function! s:replace_range(buf, l1, l2, newlines) abort
  let oldlen = a:l2 - a:l1 + 1
  let newlen = len(a:newlines)
  if newlen == 0
    return
  endif
  call setbufline(a:buf, a:l1, [a:newlines[0]])
  if newlen > 1
    silent! undojoin
    call appendbufline(a:buf, a:l1, a:newlines[1:])
  endif
  let del_start = a:l1 + newlen
  let del_end = a:l2 + newlen - 1
  if del_start <= del_end
    silent! undojoin
    call deletebufline(a:buf, del_start, del_end)
  endif
  if bufnr('%') == a:buf
    call cursor(a:l1, 1)
  endif
endfunction

function! s:apply_done(ctx, b, text, usage) abort
  let code = s:only_code(a:text)
  if empty(code)
    call llama#ui#append(a:b, "\n\n> ⚠ пустой ответ\n")
    call llama#err('llama: пустой ответ, изменения не применены')
    return
  endif
  if !bufexists(a:ctx.bufnr)
    call llama#err('llama: исходный буфер закрыт, изменения не применены')
    return
  endif
  let cur = getbufline(a:ctx.bufnr, a:ctx.l1, a:ctx.l2)
  if cur != a:ctx.lines
    call llama#ui#show_diff(a:ctx.lines, split(code, "\n", 1),
          \ 'llama: файл изменился — изменения НЕ применены')
    call llama#err('llama: файл изменился с момента запроса; смотри diff')
    return
  endif

  let newlines = split(code, "\n", 1)
  if newlines == a:ctx.lines
    call llama#ui#append(a:b, "\n\n> изменений нет\n")
    call llama#msg('llama: модель не изменила код')
    return
  endif

  call s:replace_range(a:ctx.bufnr, a:ctx.l1, a:ctx.l2, newlines)
  let g:llama_last_edit = {
        \ 'bufnr': a:ctx.bufnr,
        \ 'l1': a:ctx.l1,
        \ 'l2': a:ctx.l2,
        \ 'old': a:ctx.lines,
        \ 'new': newlines,
        \ 'file': a:ctx.path,
        \ 'kind': a:ctx.kind,
        \ }
  call llama#ui#append(a:b, "\n\n> ✅ применено: " . fnamemodify(a:ctx.path, ':t')
        \ . ':' . a:ctx.l1 . '–' . a:ctx.l2 . ' (' . len(newlines) . " строк)\n")
  call llama#ui#finish(a:b, 'u — отменить · :LlamaLastDiff — показать diff')
  call llama#msg('llama: применено (' . a:ctx.kind . '), u — отменить')
  " Возвращаемся в исходный файл: иначе u отменяет правку в панели вывода,
  " а следующая команда видит buftype=nofile.
  if llama#ui#focus_buf(a:ctx.bufnr)
    call cursor(a:ctx.l1, 1)
  endif
endfunction

function! s:run_apply(ctx) abort
  let prompt = s:prompt(a:ctx)
  let title = 'llama: ' . a:ctx.kind . ' → ' . fnamemodify(a:ctx.path, ':t')
        \ . ':' . a:ctx.l1 . '–' . a:ctx.l2
  let b = llama#ui#open_output(title)
  call llama#ui#append(b, '_генерация и применение…_' . "\n\n")
  let msgs = [
        \ {'role': 'system', 'content': s:base_system()},
        \ {'role': 'user', 'content': prompt},
        \ ]
  let req = llama#http#chat(msgs, {
        \ 'on_delta': function('s:out_delta', [b]),
        \ 'on_done': function('s:apply_done', [a:ctx, b]),
        \ 'on_error': function('s:out_error', [b]),
        \ })
  if req == 0
    return
  endif
  call llama#msg('llama: ' . a:ctx.kind . '… (:LlamaCancel — отмена)')
endfunction

function! llama#action(kind, ...) abort
  if &buftype != '' || expand('%') =~# '^llama://'
    call llama#err('llama: команда работает в обычном файле')
    return
  endif
  " Новый вызов из команд: (kind, <range>, l1, l2). Старый: (kind, l1, l2).
  let has_range = 0
  if a:0 >= 3
    let has_range = a:1
    let l1 = a:2
    let l2 = a:3
  elseif a:0 >= 2
    let has_range = 1
    let l1 = a:1
    let l2 = a:2
  else
    let l1 = 0
    let l2 = 0
  endif
  " Даже выделение в одну строку считается явным диапазоном.
  let visual = has_range > 0 && l1 > 0 && l2 >= l1
  if visual
    let range = [l1, l2]
  else
    let range = llama#context#range_at_cursor()
  endif
  if range[0] < 1 || range[1] < range[0]
    call llama#err('llama: не удалось определить фрагмент')
    return
  endif
  let lines = getline(range[0], range[1])
  if empty(lines) || len(join(lines, '')) == 0
    call llama#err('llama: пустой фрагмент')
    return
  endif
  let ctx = {
        \ 'kind': a:kind,
        \ 'l1': range[0],
        \ 'l2': range[1],
        \ 'lines': lines,
        \ 'path': expand('%:p'),
        \ 'ft': &filetype,
        \ 'bufnr': bufnr('%'),
        \ 'instruction': '',
        \ 'errors': s:error_text(),
        \ 'word': expand('<cword>'),
        \ 'context': '',
        \ }
  " Контекст проекта: определения символов из фрагмента, include-граф,
  " использования (grep) и project.md. Для apply-операций бюджет меньше,
  " потому что сам фрагмент уже отправляется отдельно.
  let apply_kind = index(['fix', 'refactor', 'doc', 'edit'], a:kind) >= 0
  let budget = apply_kind
        \ ? min([get(g:, 'llama_context_chars', 9000), 3000])
        \ : get(g:, 'llama_context_chars', 9000)
  call llama#msg('llama: собираю контекст проекта…')
  redraw
  try
    let ctx.context = llama#context#build(a:kind, join(lines, "\n"),
          \ {'skip_current': 1, 'budget': budget})
  catch
    let ctx.context = ''
    call llama#warn('llama: контекст проекта не собран: ' . v:exception)
  endtry
  if apply_kind
    call llama#server#ensure(function('s:run_apply', [ctx]))
  else
    call llama#server#ensure(function('s:run_output', [ctx]))
  endif
endfunction

" :[range]LlamaEdit — с диапазоном правит ровно его, без диапазона —
" функцию под курсором. <range> = 0/1/2 (число адресов в команде).
function! llama#edit_cmd(range, l1, l2, instruction) abort
  if a:range > 0
    call llama#edit_range(a:l1, a:l2, a:instruction)
  else
    call llama#edit(a:instruction)
  endif
endfunction

function! llama#edit(...) abort
  let instruction = a:0 ? join(a:000, ' ') : ''
  if empty(trim(instruction))
    let instruction = input('llama edit> ')
  endif
  if empty(trim(instruction))
    return
  endif
  if &buftype != ''
    call llama#err('llama: нужен обычный файл')
    return
  endif
  let range = llama#context#range_at_cursor()
  let lines = getline(range[0], range[1])
  if empty(lines)
    call llama#err('llama: пустой фрагмент')
    return
  endif
  let ctx = {
        \ 'kind': 'edit',
        \ 'l1': range[0],
        \ 'l2': range[1],
        \ 'lines': lines,
        \ 'path': expand('%:p'),
        \ 'ft': &filetype,
        \ 'bufnr': bufnr('%'),
        \ 'instruction': instruction,
        \ 'errors': [],
        \ 'word': '',
        \ 'context': '',
        \ }
  call llama#msg('llama: собираю контекст проекта…')
  redraw
  try
    let ctx.context = llama#context#build('edit', join(lines, "\n"),
          \ {'skip_current': 1,
          \  'budget': min([get(g:, 'llama_context_chars', 9000), 3000])})
  catch
    let ctx.context = ''
    call llama#warn('llama: контекст проекта не собран: ' . v:exception)
  endtry
  call llama#server#ensure(function('s:run_apply', [ctx]))
endfunction

" :'<,'>LlamaEdit — то же, но по явно выделенному диапазону.
function! llama#edit_range(l1, l2, instruction) abort
  if &buftype != ''
    call llama#err('llama: нужен обычный файл')
    return
  endif
  let range = [a:l1, a:l2]
  if range[0] < 1 || range[1] < range[0]
    call llama#err('llama: неверный диапазон')
    return
  endif
  let lines = getline(range[0], range[1])
  if empty(lines)
    call llama#err('llama: пустой фрагмент')
    return
  endif
  let instruction = a:instruction
  if empty(trim(instruction))
    let instruction = input('llama edit> ')
  endif
  if empty(trim(instruction))
    return
  endif
  let ctx = {
        \ 'kind': 'edit',
        \ 'l1': range[0],
        \ 'l2': range[1],
        \ 'lines': lines,
        \ 'path': expand('%:p'),
        \ 'ft': &filetype,
        \ 'bufnr': bufnr('%'),
        \ 'instruction': instruction,
        \ 'errors': [],
        \ 'word': '',
        \ 'context': '',
        \ }
  call llama#msg('llama: собираю контекст проекта…')
  redraw
  try
    let ctx.context = llama#context#build('edit', join(lines, "\n"),
          \ {'skip_current': 1,
          \  'budget': min([get(g:, 'llama_context_chars', 9000), 3000])})
  catch
    let ctx.context = ''
    call llama#warn('llama: контекст проекта не собран: ' . v:exception)
  endtry
  call llama#server#ensure(function('s:run_apply', [ctx]))
endfunction

function! llama#fix_errors() abort
  let errs = s:error_text()
  if empty(errs)
    call llama#warn('llama: в loclist нет ошибок для текущего файла (запустите :make / ALE)')
  endif
  call llama#action('fix')
endfunction

function! llama#last_diff() abort
  if !exists('g:llama_last_edit')
    call llama#warn('llama: ещё не было применённых изменений')
    return
  endif
  let e = g:llama_last_edit
  call llama#ui#show_diff(e.old, e.new,
        \ 'llama: ' . e.kind . ' · ' . fnamemodify(e.file, ':t') . ':' . e.l1 . '–' . e.l2)
endfunction

" ---------------------------------------------------------------- символы

function! llama#symbol() abort
  let word = expand('<cword>')
  if empty(word)
    call llama#warn('llama: под курсором нет слова')
    return
  endif
  let defs = llama#context#find_symbols(word)
  if empty(defs)
    call llama#warn('llama: не найдено в .llama/tags: ' . word . ' (нужен :LlamaIndex)')
    return
  endif
  let lines = []
  for d in defs
    call add(lines, '## ' . d.name . '  —  ' . d.file . ':' . d.line)
    call extend(lines, llama#context#excerpt(d.file, max([1, d.line - 12]), d.line + 40))
    call add(lines, '')
  endfor
  call llama#ui#show_text('llama: символ ' . word, lines)
endfunction

function! llama#callers() abort
  let word = expand('<cword>')
  if empty(word)
    call llama#warn('llama: под курсором нет слова')
    return
  endif
  let hits = llama#context#callers(word)
  if empty(hits)
    call llama#warn('llama: использований не найдено: ' . word)
    return
  endif
  call llama#ui#show_text('llama: использования ' . word, hits)
endfunction

" ---------------------------------------------------------------- индекс

let s:index_vim_job = v:null

function! s:index_out(ch, msg) abort
  let b = llama#ui#buf('llama://output')
  if b != -1
    call llama#ui#append(b, a:msg . "\n")
  endif
endfunction

function! s:index_exit(job, status) abort
  let root = llama#context#root()
  let b = llama#ui#buf('llama://output')
  if a:status == 0
    let tf = root . '/.llama/tags'
    if filereadable(tf) && stridx(&tags, tf) < 0
      execute 'set tags+=' . fnameescape(tf)
    endif
    if b != -1
      call llama#ui#append(b, "\n> ✅ индекс готов: " . root . "/.llama\n")
      call llama#ui#finish(b, 'теги добавлены в &tags · :LlamaContext — проверить контекст')
    endif
    call llama#msg('llama: индекс готов — ' . root . '/.llama')
  else
    if b != -1
      call llama#ui#append(b, "\n> ❌ индексация завершилась с кодом " . a:status . "\n")
    endif
    call llama#err('llama: индексация не удалась (код ' . a:status . ')')
  endif
  let s:index_vim_job = v:null
endfunction

function! llama#index() abort
  let root = llama#context#root()
  let script = s:root . '/bin/llama-index.sh'
  if !filereadable(script)
    call llama#err('llama: нет скрипта ' . script)
    return
  endif
  if type(s:index_vim_job) == v:t_job && job_status(s:index_vim_job) ==# 'run'
    call llama#warn('llama: индексация уже идёт')
    return
  endif
  let b = llama#ui#open_output('llama: индексация ' . root)
  call llama#ui#append(b, '_ctags по проекту… Это может занять несколько минут._' . "\n\n")
  let s:index_vim_job = job_start([script, root, root . '/.llama'], {
        \ 'out_mode': 'nl',
        \ 'out_cb': function('s:index_out'),
        \ 'err_cb': function('s:index_out'),
        \ 'exit_cb': function('s:index_exit'),
        \ })
  if job_status(s:index_vim_job) ==# 'fail'
    call llama#err('llama: не удалось запустить индексацию')
    let s:index_vim_job = v:null
    return
  endif
  call llama#msg('llama: индексация запущена в фоне')
endfunction

function! llama#context_preview() abort
  let ctx = llama#context#build('chat', '')
  if empty(ctx)
    call llama#warn('llama: контекст пуст')
    return
  endif
  let lines = [
        \ 'Корень: `' . llama#context#root() . '`',
        \ '',
        \ 'Символов: ' . len(ctx) . '  ·  примерно токенов: ' . (len(ctx) / 3),
        \ '',
        \ '```',
        \ ] + split(ctx, "\n") + ['```']
  call llama#ui#show_text('llama: контекст', lines)
endfunction

" ---------------------------------------------------------------- меню

function! s:menu_cb(id, result) abort
  let items = [
        \ ['Спросить…', 'LlamaAsk'],
        \ ['Чат', 'LlamaChat'],
        \ ['Новый чат', 'LlamaChatNew'],
        \ ['Объяснить', 'LlamaExplain'],
        \ ['Code review', 'LlamaReview'],
        \ ['Исправить и применить', 'LlamaFix'],
        \ ['Рефакторинг', 'LlamaRefactor'],
        \ ['Тесты', 'LlamaTests'],
        \ ['Doxygen', 'LlamaDoc'],
        \ ['Изменить по инструкции…', 'LlamaEdit'],
        \ ['Дополнить код (insert: C-l)', 'LlamaComplete'],
        \ ['---', ''],
        \ ['Индекс проекта', 'LlamaIndex'],
        \ ['Показать контекст', 'LlamaContext'],
        \ ['Инициализировать .llama/project.md', 'LlamaInitProject'],
        \ ['---', ''],
        \ ['Oracle: вопрос → SQL', 'LlamaOracleAsk'],
        \ ['Oracle: обновить схему', 'LlamaOracleSchema'],
        \ ['Oracle: выполнить (read-only)', 'LlamaOracleRun'],
        \ ['Oracle: explain plan', 'LlamaOracleExplain'],
        \ ['---', ''],
        \ ['Статус', 'LlamaStatus'],
        \ ['Запустить сервер', 'LlamaStart'],
        \ ['Остановить сервер', 'LlamaStop'],
        \ ['Отменить запрос', 'LlamaCancel'],
        \ ['Self-test', 'LlamaSelfTest'],
        \ ]
  if a:result < 1 || a:result > len(items)
    return
  endif
  let cmd = items[a:result - 1][1]
  if !empty(cmd)
    execute cmd
  endif
endfunction

function! llama#menu() abort
  let items = [
        \ 'Спросить…', 'Чат', 'Новый чат', 'Объяснить', 'Code review',
        \ 'Исправить и применить', 'Рефакторинг', 'Тесты', 'Doxygen',
        \ 'Изменить по инструкции…', 'Дополнить код',
        \ 'Индекс проекта', 'Показать контекст', 'Инициализировать project.md',
        \ 'Oracle: вопрос → SQL', 'Oracle: обновить схему', 'Oracle: выполнить',
        \ 'Oracle: explain plan', 'Статус', 'Запустить сервер', 'Остановить сервер',
        \ 'Отменить запрос', 'Self-test',
        \ ]
  call llama#ui#pick('llama.cpp', items, function('s:menu_cb'))
endfunction

" ---------------------------------------------------------------- self-test

function! llama#selftest() abort
  let L = []
  call add(L, '## Окружение')
  call add(L, '- Vim: ' . v:version . ' (' . (has('nvim') ? 'nvim' : 'vim') . ')')
  call add(L, '- job: ' . (has('job') ? '✅' : '❌') . ' · channel: '
        \ . (has('channel') ? '✅' : '❌') . ' · popupwin: '
        \ . (has('popupwin') ? '✅' : '❌') . ' · terminal: '
        \ . (has('terminal') ? '✅' : '❌ (не нужен)'))
  call add(L, '- curl: ' . (executable('curl') ? '✅' : '❌')
        \ . ' · ctags: ' . (executable('ctags') ? '✅' : '❌')
        \ . ' · sqlplus: ' . (executable('sqlplus') ? '✅' : '❌')
        \ . ' · docker: ' . (executable('docker') ? '✅' : '❌'))

  call add(L, '')
  call add(L, '## llama-server')
  let up = llama#server#health()
  call add(L, '- health: ' . (up ? '✅ работает' : '❌ не запущен (:LlamaStart)'))
  if up
    call add(L, '- адрес: ' . llama#cfg().url)
    let models = llama#http#models()
    call add(L, '- модели: ' . (empty(models) ? '?' : join(models, ', ')))
    let r = llama#http#sync([{'role': 'user', 'content': 'Reply with OK only.'}],
          \ {'max_tokens': 8, 'timeout': 90})
    if has_key(r, 'error')
      call add(L, '- тестовый запрос: ❌ ' . r.error)
    else
      call add(L, '- тестовый запрос: ✅ «' . substitute(trim(r.text), "\n", ' ', 'g') . '»')
    endif
  endif

  call add(L, '')
  call add(L, '## Проект')
  let root = llama#context#root()
  call add(L, '- корень: `' . root . '`')
  let tf = root . '/.llama/tags'
  let tagcount = filereadable(tf) ? str2nr(system('wc -l < ' . shellescape(tf))) : 0
  call add(L, '- .llama/tags: ' . (filereadable(tf) ? '✅ ' . tagcount . ' тегов' : '❌ нет (:LlamaIndex)'))
  call add(L, '- project.md: ' . (filereadable(root . '/.llama/project.md') ? '✅' : '❌ (:LlamaInitProject)'))
  call add(L, '- compile_commands.json: ' . (filereadable(root . '/compile_commands.json') ? '✅' : '—'))

  call add(L, '')
  call add(L, '## Oracle')
  let o = llama#oracle#test()
  call add(L, '- подключение: ' . (o[0] ? '✅ ' : '❌ ') . o[1])
  let sp = root . '/.llama/oracle-schema.md'
  let scount = filereadable(sp) ? str2nr(system('wc -l < ' . shellescape(sp))) : 0
  call add(L, '- кэш схемы: ' . (filereadable(sp) ? '✅ ' . scount . ' строк' : '❌ (:LlamaOracleSchema)'))

  call llama#ui#show_text('llama: self-test', L)
endfunction

" ---------------------------------------------------------------- statusline

function! llama#statusline() abort
  if llama#http#busy()
    return '● llama'
  endif
  return ''
endfunction

" ---------------------------------------------------------------- init

function! llama#init_project() abort
  call llama#context#init_project()
endfunction
