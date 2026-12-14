" llama#context#... — сбор контекста проекта без embeddings.
" Используются ctags (индекс .llama/tags), grep, граф #include и кэш схемы Oracle.
" Все операции локальные; сеть не используется.

let s:incdirs = {}

function! llama#context#root() abort
  if get(g:, 'llama_project_root', '') != ''
    return simplify(expand(g:llama_project_root))
  endif
  let dir = expand('%:p:h')
  if empty(dir) || !isdirectory(dir)
    let dir = getcwd()
  endif
  let dir = simplify(dir)
  let markers = ['.llama', 'compile_commands.json', '.git', 'CMakeLists.txt', 'Makefile']
  while 1
    for m in markers
      if !empty(globpath(dir, m, 1))
        return dir
      endif
    endfor
    let parent = fnamemodify(dir, ':h')
    if parent ==# dir
      break
    endif
    let dir = parent
  endwhile
  return simplify(getcwd())
endfunction

function! s:now_path() abort
  if &buftype != '' || expand('%') =~# '^llama://'
    return ''
  endif
  return expand('%:p')
endfunction

function! s:clean_code(line) abort
  let l = a:line
  let l = substitute(l, '"\(\\.\|[^"\\]\)*"', '""', 'g')
  let l = substitute(l, "'\\(\\\\.\\|[^'\\\\]\\)*'", "''", 'g')
  let l = substitute(l, '//.*$', '', '')
  let l = substitute(l, '/\*.*\*/', '', 'g')
  return l
endfunction

function! s:match_brace(start) abort
  let depth = 0
  let seen = 0
  let last = min([line('$'), a:start + 900])
  for k in range(a:start, last)
    let code = s:clean_code(getline(k))
    let opens = len(substitute(code, '[^{]', '', 'g'))
    let closes = len(substitute(code, '[^}]', '', 'g'))
    if opens > 0
      let seen = 1
    endif
    let depth += opens - closes
    if seen && depth <= 0
      return k
    endif
  endfor
  return 0
endfunction

" Возвращает [start, end] функции, содержащей строку lnum (текущий буфер).
function! llama#context#function_at_lnum(lnum) abort
  let lnum = a:lnum
  let i = lnum
  let maxup = max([1, lnum - 180])
  while i >= maxup
    let l = getline(i)
    if l =~# '(\s*[^;]*)\s*\(const\)\?\s*\(noexcept\)\?\s*\(override\)\?\s*\(final\)\?\s*{\?\s*$'
          \ && l !~# '^\s*}\?\s*\(if\|for\|while\|switch\|catch\|return\|else\)\>'
          \ && l !~# ';\s*$'
          \ && l !~# '^\s*[#/]'
      let j = i
      let found = -1
      while j <= min([line('$'), i + 6])
        if getline(j) =~# '{'
          let found = j
          break
        endif
        if getline(j) =~# ';\s*$'
          break
        endif
        let j += 1
      endwhile
      if found > 0
        let end = s:match_brace(found)
        if end > 0 && lnum >= i && lnum <= end
          return [i, end]
        endif
      endif
    endif
    let i -= 1
  endwhile
  return []
endfunction

function! llama#context#function_at_cursor() abort
  return llama#context#function_at_lnum(line('.'))
endfunction

function! llama#context#range_at_cursor() abort
  let r = llama#context#function_at_cursor()
  if !empty(r)
    return r
  endif
  return [line('.'), line('.')]
endfunction

" Возвращает [start, end] SQL-оператора вокруг курсора (грубая эвристика).
function! llama#context#sql_statement_at_cursor() abort
  let lnum = line('.')
  let first = max([1, lnum - 150])
  let last = min([line('$'), lnum + 150])
  let start = first
  let i = lnum
  while i >= first
    if getline(i) =~# ';\s*$' && i < lnum
      let start = i + 1
      break
    endif
    let i -= 1
  endwhile
  let end = last
  let i = lnum
  while i <= last
    if getline(i) =~# ';\s*$'
      let end = i
      break
    endif
    let i += 1
  endwhile
  " пропустить пустые строки в начале
  while start < end && getline(start) =~# '^\s*$'
    let start += 1
  endwhile
  return [start, end]
endfunction

function! s:numbered(start, lines) abort
  let out = []
  let i = a:start
  for l in a:lines
    call add(out, printf('%4d| %s', i, l))
    let i += 1
  endfor
  return out
endfunction

function! s:read_excerpt(file, start, end) abort
  " Для текущего файла берём буфер (в нём могут быть несохранённые правки),
  " для остальных — читаем только нужный диапазон с диска.
  if expand('%:p') ==# a:file
    let all = getline(1, min([line('$'), a:end]))
  elseif filereadable(a:file)
    let all = readfile(a:file, '', a:end)
  else
    return []
  endif
  if empty(all)
    return []
  endif
  let start = max([1, a:start])
  let end = min([len(all), a:end])
  if start > end
    return []
  endif
  return s:numbered(start, all[start - 1 : end - 1])
endfunction

function! s:find_line(file, token) abort
  let part = a:token
  if part =~# '::'
    let part = split(part, '::')[-1]
  endif
  let out = systemlist('grep -n -m 1 -w ' . shellescape(part) . ' ' . shellescape(a:file) . ' 2>/dev/null')
  if empty(out)
    return 0
  endif
  return str2nr(matchstr(out[0], '^\d\+'))
endfunction

function! s:tag_defs(root, token) abort
  let tf = a:root . '/.llama/tags'
  if !filereadable(tf)
    return []
  endif
  " Обычный тег начинается с имени; ctags с --extras=+q добавляет ещё
  " квалифицированные варианты вида Class::method. Оба варианта ищем.
  let t = '\Q' . a:token . '\E'
  let pat = '(^|::)' . t . '\t'
  let cmd = 'grep -m 3 -P ' . shellescape(pat) . ' ' . shellescape(tf) . ' 2>/dev/null'
  let lines = systemlist(cmd)
  let out = []
  for line in lines
    let parts = split(line, "\t")
    if len(parts) < 3
      continue
    endif
    let file = parts[1]
    if file !~# '^/'
      let file = a:root . '/' . file
    endif
    let file = simplify(file)
    if !filereadable(file)
      continue
    endif
    let lnum = str2nr(matchstr(line, '\tline:\zs\d\+'))
    if lnum <= 0
      let lnum = s:find_line(file, a:token)
    endif
    if lnum > 0
      call add(out, {'file': file, 'line': lnum, 'name': parts[0]})
    endif
  endfor
  return out
endfunction

function! s:include_dirs(root) abort
  if has_key(s:incdirs, a:root)
    return s:incdirs[a:root]
  endif
  let dirs = [a:root, a:root . '/include', a:root . '/src', a:root . '/../include']
  let cc = a:root . '/compile_commands.json'
  if filereadable(cc)
    let out = systemlist('grep -o ' . shellescape('"-I[^"]*"') . ' ' . shellescape(cc)
          \ . ' 2>/dev/null | sort -u | head -25')
    for l in out
      let p = substitute(l, '^"-I', '', '')
      let p = substitute(p, '"$', '', '')
      if empty(p) || p =~# '^\$'
        continue
      endif
      if p !~# '^/'
        let p = a:root . '/' . p
      endif
      call add(dirs, simplify(p))
    endfor
  endif
  call filter(dirs, 'isdirectory(v:val)')
  let s:incdirs[a:root] = uniq(sort(dirs))
  return s:incdirs[a:root]
endfunction

function! s:resolve_include(name, filedir, root) abort
  let cands = [a:filedir . '/' . a:name, a:root . '/' . a:name]
  for d in s:include_dirs(a:root)
    call add(cands, d . '/' . a:name)
  endfor
  for p in cands
    let p = simplify(p)
    if filereadable(p)
      return p
    endif
  endfor
  return ''
endfunction

function! s:find_tag(root, token) abort
  let defs = s:tag_defs(a:root, a:token)
  if empty(defs)
    return []
  endif
  let blocks = []
  for d in defs[:2]
    let start = max([1, d.line - 18])
    let end = d.line + 45
    let lines = s:read_excerpt(d.file, start, end)
    if !empty(lines)
      let rel = substitute(d.file, '^' . escape(a:root, '\') . '/', '', '')
      call add(blocks, '--- ' . rel . ':' . d.line . ' (' . d.name . ') ---' . "\n"
            \ . join(lines, "\n"))
    endif
  endfor
  return blocks
endfunction

function! s:callers(root, token) abort
  let part = a:token
  if part =~# '::'
    let part = split(part, '::')[-1]
  endif
  if len(part) < 3
    return []
  endif
  let excludes = '--exclude-dir=build --exclude-dir=.git --exclude-dir=.llama --exclude-dir=Objs --exclude-dir=CMakeFiles'
  let cmd = 'timeout 8 grep -rn -m 2 -w ' . shellescape(part)
        \ . ' --include=*.cpp --include=*.cc --include=*.cxx --include=*.h --include=*.hpp --include=*.hxx '
        \ . excludes . ' ' . shellescape(a:root) . ' 2>/dev/null | head -n 10'
  return systemlist(cmd)
endfunction

function! s:project_brief(root) abort
  let p = a:root . '/.llama/project.md'
  if filereadable(p)
    let t = join(readfile(p), "\n")
    return strpart(t, 0, 4000)
  endif
  let map = a:root . '/.llama/map.md'
  if filereadable(map)
    return strpart(join(readfile(map, '', 90), "\n"), 0, 3000)
  endif
  let lines = ['Корень проекта: ' . a:root]
  if filereadable(a:root . '/compile_commands.json')
    call add(lines, 'compile_commands.json: есть (clangd/ALE настроены)')
  endif
  if isdirectory(a:root . '/.git')
    call add(lines, 'Git-репозиторий: да')
  endif
  let files = a:root . '/.llama/files.txt'
  if filereadable(files)
    call add(lines, 'Индексированных исходников: ' . len(readfile(files)))
  endif
  let tops = glob(a:root . '/*', 1, 1)
  let dirs = []
  for t in tops
    if isdirectory(t)
      call add(dirs, fnamemodify(t, ':t'))
    endif
  endfor
  call add(lines, 'Каталоги: ' . join(dirs[:15], ', '))
  call add(lines, 'Индекс ещё не построен: выполните :LlamaIndex и заполните .llama/project.md')
  return join(lines, "\n")
endfunction

function! s:oracle_section(root, query) abort
  let p = a:root . '/.llama/oracle-schema.md'
  if !filereadable(p)
    return '- Схема Oracle не загружена. Выполните :LlamaOracleSchema.'
  endif
  let text = join(readfile(p), "\n")
  let toks = llama#context#extract_symbols(a:query)
  let out = []
  for t in toks[:8]
    let pat = '(?i)^#\+ .*\b' . escape(t, '\') . '\b.*$'
    let secs = []
    " секции отделены заголовками ## owner.table
    let parts = split(text, '\n##\s\+')
    for s in parts
      if s =~? '\<'.escape(t, '\').'\>'
        call add(secs, '## ' . s)
      endif
    endfor
    for s in secs[:2]
      if len(join(out, "\n")) < 4500
        call add(out, s)
      endif
    endfor
  endfor
  if empty(out)
    " хотя бы список таблиц
    let parts = split(text, "\n##\s\+")
    call add(out, '## ' . parts[0])
    for s in parts[1:12]
      let first = split(s, "\n")[0]
      call add(out, '## ' . first)
    endfor
  endif
  return strpart(join(out, "\n\n"), 0, 5000)
endfunction

function! s:errors_block() abort
  let out = []
  for e in getloclist(0) + getqflist()
    if get(e, 'bufnr', 0) != bufnr('%')
      continue
    endif
    call add(out, printf('%s:%d: %s %s', expand('%:t'), e.lnum, get(e, 'type', ''), e.text))
    if len(out) >= 10
      break
    endif
  endfor
  return out
endfunction

function! s:git_diff(root) abort
  if !isdirectory(a:root . '/.git') || !executable('git')
    return []
  endif
  let out = systemlist('git -C ' . shellescape(a:root) . ' diff --unified=0 -- '
        \ . shellescape(expand('%:p')) . ' 2>/dev/null | head -n 120')
  return out
endfunction

" Основная функция: собирает текстовый контекст под бюджет символов.
" opts (необязательно):
"   budget       — переопределить g:llama_context_chars
"   skip_current — не включать фрагмент текущего файла (он уже в промпте)
function! llama#context#build(kind, query, ...) abort
  let opts = a:0 ? a:1 : {}
  let root = llama#context#root()
  let budget = get(opts, 'budget', get(g:, 'llama_context_chars', 9000))
  let blocks = []
  let brief = s:project_brief(root)
  if !empty(brief)
    call add(blocks, '=== ПРОЕКТ ===' . "\n" . brief)
  endif

  let path = s:now_path()
  let ft = &filetype
  if !empty(path) && !get(opts, 'skip_current', 0)
    let rel = substitute(path, '^' . escape(root, '\') . '/', '', '')
    if ft =~# '\v^(sql|plsql)$'
      let r = llama#context#sql_statement_at_cursor()
      let lines = s:read_excerpt(path, r[0], r[1])
      if !empty(lines)
        call add(blocks, '=== ФАЙЛ: ' . rel . ' (строки ' . r[0] . '–' . r[1] . ') ===' . "\n"
              \ . join(lines, "\n"))
      endif
    elseif ft =~# '\v^(c|cpp|objc|objcpp)$'
      let r = llama#context#function_at_cursor()
      if empty(r)
        let r = [max([1, line('.') - 40]), min([line('$'), line('.') + 40])]
        let title = 'ФАЙЛ: ' . rel . ' (окрестность курсора, строки ' . r[0] . '–' . r[1] . ')'
      else
        let title = 'ФАЙЛ: ' . rel . ' (функция, строки ' . r[0] . '–' . r[1] . ')'
      endif
      let lines = s:read_excerpt(path, r[0], r[1])
      if !empty(lines)
        call add(blocks, '=== ' . title . ' ===' . "\n" . join(lines, "\n"))
      endif
      " includes / объявления из начала файла
      if r[0] > 35
        let head = s:read_excerpt(path, 1, 35)
        if !empty(head)
          call add(blocks, '=== ' . rel . ' (начало файла) ===' . "\n" . join(head, "\n"))
        endif
      endif
      " подключённые заголовки
      let src = getline(1, min([line('$'), 120]))
      let included = []
      for l in src
        let m = matchstr(l, '^\s*#\s*include\s*"\zs[^"]\+\ze"')
        if !empty(m)
          let p = s:resolve_include(m, expand('%:p:h'), root)
          if !empty(p)
            call add(included, p)
          endif
        endif
      endfor
      let added = 0
      for p in uniq(sort(included))
        if added >= 3
          break
        endif
        if p ==# path
          continue
        endif
        let lines = s:read_excerpt(p, 1, 70)
        if !empty(lines)
          call add(blocks, '=== ЗАГОЛОВОК: ' . substitute(p, '^' . escape(root, '\') . '/', '', '')
                \ . ' ===' . "\n" . join(lines, "\n"))
          let added += 1
        endif
      endfor
    endif
  endif

  " Символы из запроса/выделения — определения по ctags.
  let syms = llama#context#extract_symbols(a:query)
  let added_syms = {}
  for t in syms[:5]
    if has_key(added_syms, tolower(t))
      continue
    endif
    let added_syms[tolower(t)] = 1
    for b in s:find_tag(root, t)
      if len(join(blocks, "\n")) > budget
        break
      endif
      call add(blocks, '=== СИМВОЛ: ' . t . ' ===' . "\n" . b)
    endfor
  endfor

  " Использования — только для review/fix/impact, это самый дорогой шаг.
  if a:kind =~# '\v(review|fix|impact|callers)' && get(g:, 'llama_context_callers', 1)
    for t in syms[:2]
      let hits = s:callers(root, t)
      if !empty(hits)
        call add(blocks, '=== ИСПОЛЬЗОВАНИЯ: ' . t . ' (grep) ===' . "\n" . join(hits, "\n"))
      endif
    endfor
  endif

  if ft =~# '\v^(sql|plsql)$' || a:kind ==# 'oracle'
    let ora = s:oracle_section(root, a:query)
    if !empty(ora)
      call add(blocks, '=== ORACLE SCHEMA ===' . "\n" . ora)
    endif
  endif

  let errs = s:errors_block()
  if !empty(errs)
    call add(blocks, '=== ОШИБКИ КОМПИЛЯЦИИ/ЛИНТЕРА ===' . "\n" . join(errs, "\n"))
  endif

  let diff = s:git_diff(root)
  if !empty(diff)
    call add(blocks, '=== GIT DIFF (несохранённые изменения) ===' . "\n" . join(diff, "\n"))
  endif

  let out = []
  let used = 0
  for b in blocks
    let room = budget - used
    if room <= 200
      break
    endif
    if len(b) > room
      if room > 700
        call add(out, strpart(b, 0, room) . "\n... [контекст обрезан]")
      endif
      break
    endif
    call add(out, b)
    let used += len(b)
  endfor
  return join(out, "\n\n")
endfunction

" Символы, которые стоит искать в проекте: квалифицированные имена, CamelCase и т.п.
function! llama#context#extract_symbols(text) abort
  let raw = split(a:text, '[^A-Za-z0-9_:]\+')
  let seen = {}
  let scored = []
  let stop = {
        \ 'const': 1, 'static': 1, 'class': 1, 'struct': 1, 'public': 1, 'private': 1,
        \ 'protected': 1, 'return': 1, 'void': 1, 'int': 1, 'char': 1, 'bool': 1,
        \ 'auto': 1, 'this': 1, 'nullptr': 1, 'string': 1, 'size_t': 1, 'include': 1,
        \ 'define': 1, 'endif': 1, 'pragma': 1, 'namespace': 1, 'template': 1,
        \ 'typename': 1, 'using': 1, 'virtual': 1, 'override': 1, 'final': 1,
        \ 'std': 1, 'cout': 1, 'endl': 1, 'true': 1, 'false': 1, 'while': 1,
        \ 'for': 1, 'switch': 1, 'case': 1, 'break': 1, 'continue': 1, 'else': 1,
        \ 'select': 1, 'from': 1, 'where': 1, 'table': 1, 'insert': 1, 'update': 1,
        \ 'delete': 1, 'create': 1, 'alter': 1, 'drop': 1, 'join': 1, 'group': 1,
        \ 'order': 1, 'having': 1, 'null': 1, 'number': 1, 'varchar2': 1, 'date': 1,
        \ 'and': 1, 'or': 1, 'not': 1, 'as': 1, 'on': 1, 'by': 1, 'into': 1,
        \ }
  for tok in raw
    let t = substitute(tok, '^:+', '', '')
    let t = substitute(t, ':+$', '', '')
    if len(t) < 3 || t =~# '^\d' || has_key(seen, tolower(t)) || has_key(stop, tolower(t))
      continue
    endif
    if t =~# '^_'
      continue
    endif
    let seen[tolower(t)] = 1
    let score = 0
    if t =~# '::'
      let score += 5
    endif
    if t =~# '^\u'
      let score += 2
    endif
    if t =~# '_'
      let score += 1
    endif
    if len(t) > 7
      let score += 1
    endif
    call add(scored, [score, t])
  endfor
  call sort(scored, {a, b -> b[0] - a[0]})
  return map(scored[:9], 'v:val[1]')
endfunction

" Публичные обёртки для команд Vim.
function! llama#context#find_symbols(token) abort
  return s:tag_defs(llama#context#root(), a:token)
endfunction

function! llama#context#callers(token) abort
  if empty(a:token)
    return []
  endif
  return s:callers(llama#context#root(), a:token)
endfunction

function! llama#context#excerpt(file, start, end) abort
  return s:read_excerpt(a:file, a:start, a:end)
endfunction

function! llama#context#init_project() abort
  let root = llama#context#root()
  let dir = root . '/.llama'
  if !isdirectory(dir)
    call mkdir(dir, 'p')
  endif
  let p = dir . '/project.md'
  if filereadable(p)
    call llama#msg('llama: уже существует ' . p)
    execute 'edit ' . fnameescape(p)
    return
  endif
  let tops = []
  for t in glob(root . '/*', 1, 1)
    if isdirectory(t)
      call add(tops, '- `' . fnamemodify(t, ':t') . '/`')
    endif
  endfor
  let lines = [
        \ '# Проект: ' . fnamemodify(root, ':t'),
        \ '',
        \ '<!-- Заполните этот файл: он всегда добавляется в контекст модели. -->',
        \ '',
        \ '## Назначение',
        \ '',
        \ '(что делает проект, для кого, какие основные сценарии)',
        \ '',
        \ '## Архитектура',
        \ '',
        \ '- основные модули и их ответственность;',
        \ '- слои (UI / бизнес-логика / БД), ключевые классы;',
        \ '- как собирается проект (make/CMake, C++17) и где compile_commands.json.',
        \ '',
        \ '## Важные каталоги',
        \ '',
        \ ] + tops + [
        \ '',
        \ '## Соглашения',
        \ '',
        \ '- C++17, стиль компании (отступы, именование);',
        \ '- обработка ошибок и логирование;',
        \ '- запрещённые практики.',
        \ '',
        \ '## Oracle',
        \ '',
        \ '- PDB/SID, схема приложения, ключевые таблицы;',
        \ '- как обновляется схема (миграции/скрипты).',
        \ '',
        \ '## Подсказки модели',
        \ '',
        \ '- Не выдумывай несуществующие API: если не хватает файла — попроси его.',
        \ '- Для больших изменений предлагай пошаговый план.',
        \ '',
        \ ]
  call writefile(lines, p)
  call llama#msg('llama: создан ' . p . ' — заполните его.')
  execute 'edit ' . fnameescape(p)
endfunction
