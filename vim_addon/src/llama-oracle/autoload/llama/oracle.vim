" llama#oracle#... — Oracle через локальный sqlplus.
" Подключение только к localhost (см. ~/.config/llama-vim/oracle.env).
" Пароль передаётся sqlplus через stdin, а не в аргументах процесса.

let s:cfg = {}

function! s:conf() abort
  if !empty(s:cfg)
    return s:cfg
  endif
  let c = {'connect': '', 'schema': '', 'allow_write': 0, 'timeout': 90}
  let f = expand('~/.config/llama-vim/oracle.env')
  if filereadable(f)
    for line in readfile(f)
      let line = trim(line)
      if empty(line) || line =~# '^#'
        continue
      endif
      let m = matchlist(line, '^\([A-Za-z_][A-Za-z0-9_]*\)=\(.*\)$')
      if empty(m)
        continue
      endif
      let k = m[1]
      let v = m[2]
      if v =~# '^''.*''$' || v =~# '^".*"$'
        let v = v[1:-2]
      endif
      if k ==# 'LLAMA_ORACLE_CONNECT'
        let c.connect = v
      elseif k ==# 'LLAMA_ORACLE_SCHEMA'
        let c.schema = v
      elseif k ==# 'LLAMA_ORACLE_ALLOW_WRITE'
        let c.allow_write = str2nr(v)
      elseif k ==# 'LLAMA_ORACLE_TIMEOUT'
        let c.timeout = str2nr(v)
      endif
    endfor
  endif
  if !empty(get(g:, 'llama_oracle_connect', ''))
    let c.connect = g:llama_oracle_connect
  endif
  if !empty(get(g:, 'llama_oracle_schema', ''))
    let c.schema = g:llama_oracle_schema
  endif
  if exists('g:llama_oracle_allow_write')
    let c.allow_write = g:llama_oracle_allow_write
  endif
  if c.connect =~# '[\r\n;]'
    let c.connect = ''
  endif
  let s:cfg = c
  return c
endfunction

function! s:safe_connect() abort
  let c = s:conf()
  let s = substitute(c.connect, '^\([^/]*\)/[^@]*@', '\1/***@', '')
  return s
endfunction

function! s:lit(s) abort
  return "'" . substitute(a:s, "'", "''", 'g') . "'"
endfunction

function! s:split_csv(line) abort
  let out = []
  let cur = ''
  let q = 0
  let i = 0
  while i < len(a:line)
    let ch = a:line[i]
    if q
      if ch ==# '"'
        if i + 1 < len(a:line) && a:line[i + 1] ==# '"'
          let cur .= '"'
          let i += 1
        else
          let q = 0
        endif
      else
        let cur .= ch
      endif
    else
      if ch ==# '"'
        let q = 1
      elseif ch ==# '|'
        call add(out, cur)
        let cur = ''
      else
        let cur .= ch
      endif
    endif
    let i += 1
  endwhile
  call add(out, cur)
  return out
endfunction

function! s:exec_sql(sql, opts) abort
  return s:exec_sql_as(s:conf().connect, a:sql, a:opts)
endfunction

" То же, что s:exec_sql(), но с явным подключением.
" Нужно для команд восстановления: они работают с отдельной схемой.
function! s:exec_sql_as(connect, sql, opts) abort
  let c = s:conf()
  if empty(a:connect)
    return {'ok': 0, 'out': '', 'err': 'Oracle не настроен: ~/.config/llama-vim/oracle.env'}
  endif
  let lines = [
        \ 'SET DEFINE OFF',
        \ 'SET SERVEROUTPUT ON SIZE UNLIMITED FORMAT WRAPPED',
        \ 'SET FEEDBACK OFF',
        \ 'SET VERIFY OFF',
        \ 'SET ECHO OFF',
        \ 'SET SQLBLANKLINES ON',
        \ 'SET PAGESIZE 50000',
        \ 'SET LINESIZE 32767',
        \ 'SET LONG 1000000',
        \ 'SET LONGCHUNKSIZE 1000000',
        \ 'SET TRIMOUT ON',
        \ 'SET TRIMSPOOL ON',
        \ 'SET TAB OFF',
        \ 'SET EXITCOMMIT OFF',
        \ ]
  if get(a:opts, 'csv', 1)
    call add(lines, "SET MARKUP CSV ON DELIMITER '|' QUOTE ON")
  else
    call add(lines, 'SET MARKUP CSV OFF')
  endif
  call add(lines, 'CONNECT ' . a:connect)
  call extend(lines, split(a:sql, "\n", 1))
  call add(lines, 'EXIT')

  let timeout = get(a:opts, 'timeout', c.timeout)
  if timeout <= 0
    let timeout = c.timeout
  endif
  let cmd = 'timeout ' . timeout . ' sqlplus -S -L /nolog'
  let out = system(cmd, join(lines, "\n") . "\n")
  let rc = v:shell_error
  let bad = out =~# '\v(^|\n)(ORA-|SP2-|PLS-|TNS-)'
  if rc == 124
    let out .= "\n-- таймаут " . timeout . " c (timeout)"
  endif
  return {'ok': (rc == 0 && !bad), 'out': out, 'err': bad ? 'SQL*Plus вернул ошибку' : ''}
endfunction

function! s:query(sql) abort
  return s:query_as(s:conf().connect, a:sql)
endfunction

function! s:query_as(connect, sql) abort
  let sql = trim(a:sql)
  if !empty(sql) && sql !~# ';\s*$'
    let sql .= ';'
  endif
  let r = s:exec_sql_as(a:connect, sql, {'csv': 1})
  if !r.ok
    return []
  endif
  let rows = []
  for line in split(r.out, "\n")
    let line = substitute(line, '\r$', '', '')
    if empty(trim(line))
      continue
    endif
    if line =~# '\v^(ORA-|SP2-|PLS-|TNS-|no rows|Disconnected|Connected\.)'
      continue
    endif
    call add(rows, s:split_csv(line))
  endfor
  return rows
endfunction

function! s:pretty_csv(out) abort
  let rows = []
  for line in split(a:out, "\n")
    let line = substitute(line, '\r$', '', '')
    if empty(trim(line))
      continue
    endif
    if line =~# '\v^(ORA-|SP2-|PLS-|TNS-)'
      call add(rows, [line])
      continue
    endif
    call add(rows, s:split_csv(line))
  endfor
  if empty(rows)
    return ['(нет строк)']
  endif
  let ncol = min([max(map(copy(rows), 'len(v:val)')), 20])
  let widths = repeat([3], ncol)
  for r in rows
    for i in range(min([ncol, len(r)]))
      let w = strdisplaywidth(r[i])
      if w > widths[i]
        let widths[i] = w
      endif
    endfor
  endfor
  call map(widths, 'min([v:val, 48])')
  let out = []
  for r in rows
    let cells = []
    for i in range(ncol)
      let v = i < len(r) ? r[i] : ''
      if strdisplaywidth(v) > widths[i]
        let v = strcharpart(v, 0, widths[i] - 1) . '…'
      endif
      call add(cells, v . repeat(' ', widths[i] - strdisplaywidth(v)))
    endfor
    call add(out, join(cells, ' | '))
  endfor
  if len(out) > 1
    call insert(out, join(map(copy(widths), 'repeat("-", v:val)'), '-+-'), 1)
  endif
  return out
endfunction

function! llama#oracle#exec(sql, opts) abort
  return s:exec_sql(a:sql, a:opts)
endfunction

function! llama#oracle#exec_as(connect, sql, opts) abort
  return s:exec_sql_as(a:connect, a:sql, a:opts)
endfunction

function! s:strip_comments(sql) abort
  let s = substitute(a:sql, '/\*.\{-}\*/', '', 'g')
  let s = substitute(s, '--[^\n]*', '', 'g')
  return trim(s)
endfunction

function! s:first_word(sql) abort
  let s = s:strip_comments(a:sql)
  return toupper(matchstr(s, '^[A-Za-z]\+'))
endfunction

function! s:is_readonly(sql) abort
  let st = s:strip_comments(a:sql)
  let w = toupper(matchstr(st, '^[A-Za-z]\+'))
  if index(['SELECT', 'WITH', 'EXPLAIN', 'DESC', 'DESCRIBE', 'SHOW'], w) < 0
    return 0
  endif
  if st =~? '\<for\s\+update\>'
    return 0
  endif
  " несколько операторов в read-only не разрешаем
  let body = substitute(st, ';\s*$', '', '')
  if body =~# ';'
    return 0
  endif
  return 1
endfunction

function! s:statement_from_range(l1, l2) abort
  if a:l1 > 0 && a:l2 > 0 && !(a:l1 == a:l2 && a:l1 == line('.'))
    return join(getline(a:l1, a:l2), "\n")
  endif
  if &filetype =~# '\v^(sql|plsql)$' || expand('%') =~# '^llama://oracle-sql'
    let r = llama#context#sql_statement_at_cursor()
    let s = join(getline(r[0], r[1]), "\n")
    if empty(trim(s)) || (expand('%') =~# '^llama://oracle-sql' && len(getline(1, '$')) < 30)
      let s = join(getline(1, '$'), "\n")
    endif
    return s
  endif
  return join(getline(1, '$'), "\n")
endfunction

function! s:with_semicolon(sql) abort
  let s = trim(a:sql)
  if empty(s)
    return s
  endif
  if s !~# ';\s*$'
    let s .= ';'
  endif
  return s
endfunction

function! llama#oracle#run(l1, l2, bang) abort
  let sql = s:statement_from_range(a:l1, a:l2)
  if empty(trim(sql))
    call llama#err('llama: пустой SQL')
    return
  endif
  let ro = s:is_readonly(sql)
  let c = s:conf()
  if !ro
    if !c.allow_write
      call llama#err('llama: запись запрещена. Разрешите LLAMA_ORACLE_ALLOW_WRITE=1 в oracle.env')
      return
    endif
    if !a:bang
      call llama#err('llama: для изменения нужен :LlamaOracleRun! (с подтверждением)')
      return
    endif
    if input('Выполнить изменение в Oracle? (y/N) ') !~? '^\s*y'
      call llama#msg('llama: отменено')
      return
    endif
  endif
  let sql2 = s:with_semicolon(sql)
  if !ro
    let sql2 .= "\nCOMMIT;"
  endif
  call llama#msg('llama: выполняю Oracle ' . (ro ? '(read-only)' : '(изменение)') . '…')
  let t0 = reltime()
  let r = s:exec_sql(sql2, {'csv': ro})
  let dt = printf('%.1f', reltimefloat(reltime(t0)))
  let lines = []
  if ro && r.ok
    call extend(lines, s:pretty_csv(r.out))
  else
    call extend(lines, split(r.out, "\n"))
  endif
  if empty(lines)
    let lines = ['(пустой ответ)']
  endif
  call add(lines, '')
  call add(lines, '---')
  call add(lines, (r.ok ? '✅' : '❌') . ' ' . (ro ? 'read-only' : 'изменение, COMMIT выполнен')
        \ . ' · ' . dt . ' c · ' . s:safe_connect())
  call llama#ui#show_text('Oracle · ' . (ro ? 'SELECT' : 'DML/DDL'), lines)
  if r.ok
    call llama#msg('llama: Oracle готово (' . dt . ' c)')
  else
    call llama#err('llama: Oracle вернул ошибку — см. панель вывода')
  endif
endfunction

function! llama#oracle#explain(l1, l2) abort
  let sql = s:with_semicolon(s:statement_from_range(a:l1, a:l2))
  let sql = substitute(sql, ';\s*$', '', '')
  if empty(trim(sql))
    call llama#err('llama: пустой SQL')
    return
  endif
  let q = "EXPLAIN PLAN SET STATEMENT_ID='LLAMA_VIM' FOR " . sql . ";\n"
        \ . "SELECT PLAN_TABLE_OUTPUT FROM TABLE(DBMS_XPLAN.DISPLAY(NULL,'LLAMA_VIM','BASIC +PREDICATE +ALIAS +NOTE'));"
  let r = s:exec_sql(q, {'csv': 0})
  let lines = split(r.out, "\n")
  call add(lines, '')
  call add(lines, '---')
  call add(lines, (r.ok ? '✅' : '❌') . ' explain · ' . s:safe_connect())
  call llama#ui#show_text('Oracle · explain plan', lines)
  if !r.ok
    call llama#err('llama: explain завершился с ошибкой — см. панель')
  endif
endfunction

function! llama#oracle#describe(table) abort
  if a:table !~# '^[A-Za-z0-9_$#.@]\+$'
    call llama#err('llama: недопустимое имя таблицы')
    return
  endif
  let r = s:exec_sql('DESC ' . a:table . ';', {'csv': 0})
  let lines = split(r.out, "\n")
  call llama#ui#show_text('Oracle · DESC ' . a:table, lines)
endfunction

function! s:owners(owner) abort
  let c = s:conf()
  if !empty(a:owner)
    return [toupper(a:owner)]
  endif
  if !empty(c.schema)
    return map(split(c.schema, ','), 'toupper(trim(v:val))')
  endif
  let sys = "'SYS','SYSTEM','OUTLN','DBSNMP','APPQOSSYS','AUDSYS','CTXSYS','DVSYS','DVF',"
        \ . "'GSMADMIN_INTERNAL','GSMCATUSER','GSMUSER','LBACSYS','MDSYS','OJVMSYS','OLAPSYS',"
        \ . "'ORDSYS','ORDDATA','REMOTE_SCHEDULER_AGENT','SI_INFORMTN_SCHEMA','SYS$UMF',"
        \ . "'SYSBACKUP','SYSDG','SYSKM','SYSRAC','WMSYS','XDB','XS$NULL','ANONYMOUS',"
        \ . "'DBSFWUSER','DGPDB_INT','GGSHAREDCAP','GGSYS','GSMROOTUSER','MDDATA','PDBADMIN',"
        \ . "'VECSYS','DIP'"
  let sql = "SELECT username FROM all_users WHERE username NOT IN (" . sys
        \ . ") AND EXISTS (SELECT 1 FROM all_tables t WHERE t.owner = all_users.username) ORDER BY 1;"
  let rows = s:query(sql)
  return map(rows[1:], 'v:val[0]')
endfunction

function! llama#oracle#schema(...) abort
  let owner = a:0 ? a:1 : ''
  call llama#msg('llama: читаю схему Oracle…')
  let c = s:conf()
  if empty(c.connect)
    call llama#err('llama: нет подключения (oracle.env)')
    return
  endif
  let owners = s:owners(owner)
  let L = [
        \ '# Oracle schema',
        \ '',
        \ '- подключение: `' . s:safe_connect() . '`',
        \ '- обновлено: ' . strftime('%Y-%m-%d %H:%M:%S'),
        \ '- схемы: ' . (empty(owners) ? '(нет пользовательских схем)' : join(owners, ', ')),
        \ '',
        \ ]
  if empty(owners)
    call add(L, 'В базе нет пользовательских схем с таблицами (только системные).')
    call add(L, '')
    call add(L, 'Создайте схему приложения или укажите `LLAMA_ORACLE_SCHEMA` в oracle.env.')
  endif

  let total_tables = 0
  let truncated = 0
  let index = []
  for ow in owners
    let tabs = s:query("SELECT t.table_name, NVL(c.comments,' ') FROM all_tables t "
          \ . "LEFT JOIN all_tab_comments c ON c.owner=t.owner AND c.table_name=t.table_name "
          \ . "WHERE t.owner=" . s:lit(ow) . " ORDER BY t.table_name;")
    let cols = s:query("SELECT table_name, column_name, data_type, data_length, "
          \ . "NVL(data_precision,-1), NVL(data_scale,-1), nullable "
          \ . "FROM all_tab_columns WHERE owner=" . s:lit(ow)
          \ . " ORDER BY table_name, column_id;")
    let cons = s:query("SELECT c.table_name, c.constraint_type, cc.column_name, "
          \ . "NVL(c.r_constraint_name,' '), NVL(c.search_condition,' ') "
          \ . "FROM all_constraints c JOIN all_cons_columns cc "
          \ . "ON c.owner=cc.owner AND c.constraint_name=cc.constraint_name "
          \ . "WHERE c.owner=" . s:lit(ow) . " AND c.constraint_type IN ('P','R','U') "
          \ . "ORDER BY c.table_name, cc.position;")
    let objs = s:query("SELECT object_type, object_name, status FROM all_objects "
          \ . "WHERE owner=" . s:lit(ow) . " AND object_type IN "
          \ . "('PACKAGE','PACKAGE BODY','PROCEDURE','FUNCTION','TRIGGER','SEQUENCE','TYPE','TYPE BODY','SYNONYM','VIEW') "
          \ . "ORDER BY object_type, object_name;")

    let colmap = {}
    for r in cols[1:]
      if len(r) < 7
        continue
      endif
      if !has_key(colmap, r[0])
        let colmap[r[0]] = []
      endif
      call add(colmap[r[0]], r)
    endfor
    let conmap = {}
    for r in cons[1:]
      if len(r) < 4
        continue
      endif
      if !has_key(conmap, r[0])
        let conmap[r[0]] = []
      endif
      call add(conmap[r[0]], r)
    endfor

    for trow in tabs[1:]
      let tname = trow[0]
      let tcomment = get(trow, 1, '')
      let total_tables += 1
      if total_tables > 200
        let truncated = 1
        break
      endif
      call add(index, '- ' . ow . '.' . tname)
      call add(L, '')
      call add(L, '## ' . ow . '.' . tname . (empty(trim(tcomment)) ? '' : ' — ' . tcomment))
      call add(L, '')
      call add(L, 'Колонки:')
      let cl = get(colmap, tname, [])
      for r in cl[:79]
        let typ = r[2]
        if r[2] =~? '\v(CHAR|VARCHAR2|NVARCHAR2|RAW)' && str2nr(r[3]) > 0
          let typ .= '(' . r[3] . ')'
        elseif r[2] =~? '\v(NUMBER|DECIMAL|NUMERIC)' && str2nr(r[4]) >= 0
          let typ .= '(' . r[4] . (str2nr(r[5]) >= 0 ? ',' . r[5] : '') . ')'
        endif
        call add(L, '- ' . r[1] . ' ' . typ . (r[6] ==# 'N' ? ' NOT NULL' : ''))
      endfor
      if len(cl) > 80
        call add(L, '- … ещё ' . (len(cl) - 80) . ' колонок')
      endif
      let cl2 = get(conmap, tname, [])
      let pk = filter(copy(cl2), 'v:val[1] ==# "P"')
      let fk = filter(copy(cl2), 'v:val[1] ==# "R"')
      let uq = filter(copy(cl2), 'v:val[1] ==# "U"')
      if !empty(pk)
        call add(L, 'PK: ' . join(map(copy(pk), 'v:val[2]'), ', '))
      endif
      if !empty(uq)
        call add(L, 'UNIQUE: ' . join(map(copy(uq), 'v:val[2]'), ', '))
      endif
      for r in fk
        call add(L, 'FK: ' . r[2] . ' → ' . substitute(r[3], '_', '.', '') . ' (' . trim(get(r, 4, '')) . ')')
      endfor
    endfor

    if !empty(objs[1:])
      call add(L, '')
      call add(L, '## ' . ow . ' · объекты')
      call add(L, '')
      for r in objs[1:200]
        call add(L, '- ' . r[0] . ' ' . r[1] . ' [' . get(r, 2, '') . ']')
      endfor
    endif
  endfor

  if truncated
    call add(L, '')
    call add(L, '> Схема обрезана: показаны первые 200 таблиц.')
  endif
  " Индекс таблиц — в начало, после заголовка.
  let head = L[:5]
  let rest = L[6:]
  let L = head + ['## Таблицы (индекс)'] + index + [''] + rest

  let root = llama#context#root()
  let dir = root . '/.llama'
  if !isdirectory(dir)
    call mkdir(dir, 'p')
  endif
  let file = dir . '/oracle-schema.md'
  call writefile(L, file)
  let summary = [
        \ 'Схема загружена: ' . file,
        \ '',
        \ 'Схемы: ' . (empty(owners) ? '(нет)' : join(owners, ', ')),
        \ 'Таблиц: ' . total_tables . (truncated ? ' (обрезано)' : ''),
        \ 'Строк в файле: ' . len(L),
        \ '',
        \ 'Дальше: :LlamaOracleAsk <вопрос> — SQL по схеме.',
        \ '       :LlamaOracleSchema! — перезагрузить (команда и так перезаписывает файл).',
        \ ]
  call llama#ui#show_text('Oracle · схема', summary)
  call llama#msg('llama: схема сохранена в ' . file)
endfunction

" :LlamaOracleSchema [owner] — обновить кэш схемы.
" :LlamaOracleSchema! — дополнительно перечитать oracle.env.
function! llama#oracle#schema_cmd(owner, bang) abort
  if a:bang
    let s:cfg = {}
    call llama#msg('llama: настройки Oracle перечитаны из oracle.env')
  endif
  call llama#oracle#schema(a:owner)
endfunction

function! llama#oracle#ask_start(...) abort
  let text = a:0 ? join(a:000, ' ') : ''
  if empty(trim(text))
    let text = input('Oracle> ')
  endif
  if empty(trim(text))
    return
  endif
  call llama#oracle#ask(text)
endfunction

function! s:on_sql_delta(b, text) abort
  call llama#ui#append(a:b, a:text)
endfunction

function! s:on_sql_done(b, text, usage) abort
  let code = a:text
  if code =~# '```'
    let start = match(code, '```[^\n]*\n')
    if start >= 0
      let code = strpart(code, start)
      let code = substitute(code, '^```[^\n]*\n', '', '')
      let code = substitute(code, '\n\s*```\s*$', '', '')
    endif
  endif
  let code = substitute(code, '^\s*\n\+', '', '')
  let code = substitute(code, '\n\+$', '', '')
  call llama#ui#set_lines(a:b, [
        \ '-- llama.cpp · Oracle SQL · ' . strftime('%Y-%m-%d %H:%M'),
        \ '-- <Leader>or — выполнить (read-only), <Leader>oe — explain plan',
        \ '-- <Leader>oq — спросить ещё',
        \ '',
        \ ] + split(code, "\n"))
  call setbufvar(a:b, '&filetype', 'sql')
  call setbufvar(a:b, '&modified', 0)
  call llama#msg('llama: SQL готов — <Leader>or выполнить')
endfunction

function! s:on_sql_error(b, msg) abort
  call llama#ui#append(a:b, "\n\n-- ⚠ " . a:msg . "\n")
  call llama#err('llama: ' . a:msg)
endfunction

function! s:sql_fail(b, msg) abort
  if bufexists(a:b)
    call llama#ui#append(a:b, "\n\n-- ⚠ " . a:msg . "\n")
  endif
  call llama#err('llama: ' . a:msg)
endfunction

function! s:send_sql(b, prompt, cfg) abort
  let msgs = [
        \ {'role': 'system', 'content': a:cfg.system},
        \ {'role': 'user', 'content': a:prompt},
        \ ]
  let req = llama#http#chat(msgs, {
        \ 'on_delta': function('s:on_sql_delta', [a:b]),
        \ 'on_done': function('s:on_sql_done', [a:b]),
        \ 'on_error': function('s:on_sql_error', [a:b]),
        \ 'max_tokens': min([a:cfg.max_tokens, 600]),
        \ })
  if req == 0
    return
  endif
  call llama#msg('llama: генерация SQL… (:LlamaCancel — отмена)')
endfunction

function! llama#oracle#ask(text) abort
  let cfg = llama#cfg()
  let ctx = llama#context#build('oracle', a:text)
  let prompt = "Схема и контекст:\n" . ctx . "\n\nЗадача: " . a:text
        \ . "\n\nСгенерируй корректный SQL/PL/SQL для Oracle. "
        \ . "Верни ТОЛЬКО SQL, без markdown-ограждений и пояснений."
  let b = llama#ui#open('llama://oracle-sql', 'botright', 14)
  call llama#ui#set_lines(b, ['-- генерация SQL…', ''])
  call setbufvar(b, '&filetype', 'sql')
  call setbufvar(b, '&modifiable', 1)
  call llama#server#ensure(function('s:send_sql', [b, prompt, cfg]),
        \ function('s:sql_fail', [b]))
endfunction

function! llama#oracle#test() abort
  if !executable('sqlplus')
    return [0, 'sqlplus не найден']
  endif
  let c = s:conf()
  if empty(c.connect)
    return [0, 'нет ~/.config/llama-vim/oracle.env']
  endif
  let r = s:exec_sql('SELECT 1 AS OK FROM dual;', {'csv': 1})
  if r.ok
    return [1, s:safe_connect()]
  endif
  return [0, substitute(join(split(r.out, "\n")[0:2], ' '), "\n", ' ', 'g')]
endfunction

" :LlamaOracleTest — быстрая проверка подключения и настроек.
function! llama#oracle#show_test() abort
  let c = s:conf()
  let rc = s:restore_conf()
  let r = llama#oracle#test()
  let L = [
        \ '# Oracle · проверка',
        \ '',
        \ '- sqlplus: ' . (executable('sqlplus') ? '✅ найден' : '❌ не найден'),
        \ '- конфиг: `' . expand('~/.config/llama-vim/oracle.env') . '`',
        \ '- подключение: ' . (r[0] ? '✅ ' : '❌ ')
        \ . (empty(c.connect) ? 'не настроено' : '`' . s:safe_connect() . '`'),
        \ '- запись: ' . (c.allow_write
        \     ? 'разрешена в oracle.env (нужен :LlamaOracleRun! и подтверждение)'
        \     : 'запрещена (read-only)'),
        \ '- отдельная схема: ' . (empty(rc.connect)
        \     ? 'не создана (:LlamaOracleSchemaCreate!)'
        \     : '`' . rc.user . '`'),
        \ '- таймаут: ' . c.timeout . ' c',
        \ '',
        \ '## Результат',
        \ '',
        \ (r[0] ? '✅ ' : '❌ ') . r[1],
        \ '',
        \ 'Команды: :LlamaOracleSchema — схема, :LlamaOracleAsk — SQL, '
        \ . ':LlamaOracleRun — выполнить.',
        \ ]
  call llama#ui#show_text('Oracle · test', L)
endfunction

function! llama#oracle#commit() abort
  let r = s:exec_sql('COMMIT;', {'csv': 0})
  call llama#ui#show_text('Oracle · COMMIT', split(r.out, "\n"))
endfunction

function! llama#oracle#rollback() abort
  let r = s:exec_sql('ROLLBACK;', {'csv': 0})
  call llama#ui#show_text('Oracle · ROLLBACK', split(r.out, "\n"))
endfunction

" ---------------------------------------------------------------- restore schema

" Отдельная схема в FREEPDB1 для восстановления прикладных скриптов.
" Она не трогает SYSTEM/PDBADMIN и не требует правки основного oracle.env.

function! s:restore_env_file() abort
  return expand('~/.config/llama-vim/oracle-restore.env')
endfunction

function! s:restore_conf() abort
  let c = {'connect': '', 'user': '', 'tablespace': '', 'file': s:restore_env_file()}
  if filereadable(c.file)
    for line in readfile(c.file)
      let line = trim(line)
      if empty(line) || line =~# '^#'
        continue
      endif
      let m = matchlist(line, '^\([A-Za-z_][A-Za-z0-9_]*\)=\(.*\)$')
      if empty(m)
        continue
      endif
      let k = m[1]
      let v = m[2]
      if v =~# '^''.*''$' || v =~# '^".*"$'
        let v = v[1:-2]
      endif
      if k ==# 'LLAMA_ORACLE_RESTORE_CONNECT'
        let c.connect = v
      elseif k ==# 'LLAMA_ORACLE_RESTORE_USER'
        let c.user = v
      elseif k ==# 'LLAMA_ORACLE_RESTORE_TABLESPACE'
        let c.tablespace = v
      endif
    endfor
  endif
  if !empty(get(g:, 'llama_oracle_restore_user', ''))
    let c.user = g:llama_oracle_restore_user
  endif
  if !empty(get(g:, 'llama_oracle_restore_connect', ''))
    let c.connect = g:llama_oracle_restore_connect
  endif
  if !empty(get(g:, 'llama_oracle_restore_tablespace', ''))
    let c.tablespace = g:llama_oracle_restore_tablespace
  endif
  if empty(c.user) && !empty(c.connect)
    let c.user = matchstr(c.connect, '^[^/]*')
  endif
  if empty(c.user)
    let c.user = 'LLAMA_RESTORE'
  endif
  if empty(c.tablespace)
    let c.tablespace = 'USERS'
  endif
  let c.user = toupper(trim(c.user))
  let c.tablespace = toupper(trim(c.tablespace))
  if c.connect =~# '[\r\n;]'
    let c.connect = ''
  endif
  return c
endfunction

function! s:valid_schema_name(name) abort
  return a:name =~# '^[A-Za-z][A-Za-z0-9_$#]\{0,29}$'
endfunction

function! s:valid_tablespace(name) abort
  return a:name =~# '^[A-Za-z][A-Za-z0-9_$#]\{0,29}$'
endfunction

function! s:schema_arg(arg) abort
  let n = empty(a:arg) ? s:restore_conf().user : a:arg
  return toupper(trim(n))
endfunction

function! s:restore_suffix() abort
  let c = s:conf()
  let i = strridx(c.connect, '@')
  return i < 0 ? '' : strpart(c.connect, i)
endfunction

function! s:mask_connect(connect) abort
  if empty(a:connect)
    return '(нет)'
  endif
  return substitute(a:connect, '^\([^/]*\)/[^@]*@', '\1/***@', '')
endfunction

function! s:scalar(sql) abort
  let rows = s:query(a:sql)
  if len(rows) < 2 || empty(rows[1])
    return ''
  endif
  return rows[1][0]
endfunction

function! s:schema_exists(name) abort
  return s:scalar("SELECT COUNT(*) FROM all_users WHERE username = " . s:lit(a:name)) ==# '1'
endfunction

function! s:schema_ts_ok(name) abort
  return s:scalar("SELECT COUNT(*) FROM dba_tablespaces WHERE tablespace_name = "
        \ . s:lit(a:name) . " AND contents = 'PERMANENT'") ==# '1'
endfunction

function! s:gen_password() abort
  let seed = sha256(reltimestr(reltime()) . localtime() . getpid() . rand())
  return 'L' . toupper(seed[0:5]) . seed[6:11] . printf('%d', str2nr(seed[12:15], 16))
endfunction

function! s:password_ok(pw) abort
  " Пароль попадает в строку CONNECT user/pass@...; ограничиваем спецсимволы.
  return a:pw =~# '^[A-Za-z0-9_$#.!%*+=?-]\{8,30}$'
endfunction

function! s:restore_password(rc, name) abort
  let pw = get(g:, 'llama_oracle_restore_password', '')
  if empty(pw) && !empty(a:rc.connect) && a:rc.user ==# a:name
    let pw = matchstr(a:rc.connect, '^[^/]*/\zs[^@]*')
  endif
  if empty(pw)
    let pw = inputsecret('Пароль для схемы ' . a:name . ' (пусто — сгенерировать): ')
  endif
  if empty(pw)
    let pw = s:gen_password()
  endif
  return pw
endfunction

function! s:grant_sql(name) abort
  let id = '"' . a:name . '"'
  return 'GRANT CONNECT, RESOURCE TO ' . id . ";\n"
        \ . 'GRANT CREATE TABLE, CREATE VIEW, CREATE SEQUENCE, CREATE PROCEDURE, '
        \ . 'CREATE TYPE, CREATE TRIGGER, CREATE SYNONYM, CREATE JOB, '
        \ . 'CREATE MATERIALIZED VIEW TO ' . id . ';'
endfunction

function! s:create_sql(name, pw, tablespace, exists) abort
  let id = '"' . a:name . '"'
  let ts = '"' . a:tablespace . '"'
  let sql = []
  if a:exists
    call add(sql, 'ALTER USER ' . id . ' IDENTIFIED BY "' . a:pw . '";')
    call add(sql, 'ALTER USER ' . id . ' DEFAULT TABLESPACE ' . ts
          \ . ' QUOTA UNLIMITED ON ' . ts . ';')
  else
    call add(sql, 'CREATE USER ' . id . ' IDENTIFIED BY "' . a:pw . '"')
    call add(sql, '  DEFAULT TABLESPACE ' . ts . ' QUOTA UNLIMITED ON ' . ts . ';')
  endif
  call add(sql, s:grant_sql(a:name))
  return join(sql, "\n")
endfunction

function! s:restore_schema_lines(name, tablespace, exists, rc, foreign) abort
  return [
        \ '# Oracle · отдельная схема',
        \ '',
        \ '- основное подключение: `' . s:safe_connect() . '`',
        \ '- файл восстановления: `' . a:rc.file . '`',
        \ '- схема: `' . a:name . '`',
        \ '- tablespace: `' . a:tablespace . '`',
        \ '- существует: ' . (a:exists
        \     ? (a:foreign ? 'да (чужая схема — изменение запрещено)'
        \                  : 'да (пароль, квота и гранты будут обновлены)')
        \     : 'нет'),
        \ '- запись: ' . (s:conf().allow_write
        \     ? 'разрешена в oracle.env'
        \     : 'запрещена (LLAMA_ORACLE_ALLOW_WRITE=0)'),
        \ '',
        \ '## SQL',
        \ '',
        \ '```sql',
        \ ] + split(s:create_sql(a:name, '***', a:tablespace, a:exists), "\n") + [
        \ '```',
        \ '',
        \ 'Пароль будет сгенерирован или запрошен при выполнении и сохранён в',
        \ '`oracle-restore.env` с правами 600.',
        \ '',
        \ 'Выполнить: `:LlamaOracleSchemaCreate! ' . a:name . '`',
        \ ]
endfunction

" :LlamaOracleSchemaCreate [name]  — показать план.
" :LlamaOracleSchemaCreate! [name] — создать схему (нужен allow_write).
function! llama#oracle#schema_create(name, bang) abort
  let name = s:schema_arg(a:name)
  let ts = s:restore_conf().tablespace
  if !s:valid_schema_name(name)
    call llama#err('llama: недопустимое имя схемы: ' . name)
    return
  endif
  if !s:valid_tablespace(ts)
    call llama#err('llama: недопустимое имя tablespace: ' . ts)
    return
  endif
  let c = s:conf()
  if empty(c.connect)
    call llama#err('llama: нет подключения (oracle.env)')
    return
  endif
  let rc = s:restore_conf()
  let exists = s:schema_exists(name)
  let foreign = exists && name !=# rc.user
  if !a:bang
    let L = s:restore_schema_lines(name, ts, exists, rc, foreign)
    if foreign
      call add(L, '')
      call add(L, '⚠ Схема уже существует и не является restore-схемой (`' . rc.user . '`).')
      call add(L, '  Плагин не меняет пароль/гранты чужих схем. Выберите другое имя.')
    endif
    call llama#ui#show_text('Oracle · создать схему ' . name, L)
    return
  endif
  if foreign
    call llama#err('llama: схема ' . name . ' уже существует и не является restore-схемой '
          \ . rc.user . ' — менять её пароль/гранты запрещено')
    return
  endif
  if !c.allow_write
    call llama#err('llama: запись запрещена. Разрешите LLAMA_ORACLE_ALLOW_WRITE=1 в oracle.env')
    return
  endif
  if !s:schema_ts_ok(ts)
    call llama#err('llama: tablespace ' . ts . ' не найден или не PERMANENT')
    return
  endif
  if input('Создать/обновить схему ' . name . ' в FREEPDB1? (y/N) ') !~? '^\s*y'
    call llama#msg('llama: отменено')
    return
  endif
  let pw = s:restore_password(rc, name)
  if !s:password_ok(pw)
    call llama#err('llama: пароль должен быть 8–30 символов: буквы, цифры и _ $ # . ! % * + = ? -')
    return
  endif
  let suffix = s:restore_suffix()
  if empty(suffix)
    call llama#err('llama: в oracle.env нет части @host:port/service — некуда создать схему')
    return
  endif
  call llama#msg('llama: ' . (exists ? 'обновляю' : 'создаю') . ' схему ' . name . '…')
  let sql = s:create_sql(name, pw, ts, exists)
  let r = s:exec_sql(sql, {'csv': 0})
  if !r.ok
    call llama#ui#show_text('Oracle · ошибка создания схемы ' . name,
          \ split(r.out, "\n") + ['', '---', '❌ ' . s:safe_connect()])
    call llama#err('llama: не удалось создать схему ' . name)
    return
  endif
  let connect = name . '/' . pw . suffix
  let lines = [
        \ '# Создано llama.vim ' . strftime('%Y-%m-%d %H:%M:%S'),
        \ '# Отдельная схема для восстановления прикладных скриптов.',
        \ '# Пароль хранится здесь; не добавляйте файл в git.',
        \ "LLAMA_ORACLE_RESTORE_CONNECT='" . connect . "'",
        \ "LLAMA_ORACLE_RESTORE_USER='" . name . "'",
        \ "LLAMA_ORACLE_RESTORE_TABLESPACE='" . ts . "'",
        \ ]
  try
    call writefile(lines, rc.file)
    call setfperm(rc.file, 'rw-------')
  catch
    call llama#err('llama: схема создана, но не удалось записать ' . rc.file . ': ' . v:exception)
    return
  endtry
  call llama#ui#show_text('Oracle · схема ' . name, [
        \ '# Oracle · схема создана',
        \ '',
        \ '- схема: `' . name . '`',
        \ '- tablespace: `' . ts . '`',
        \ '- подключение: `' . s:mask_connect(connect) . '`',
        \ '- сохранено: `' . rc.file . '` (chmod 600)',
        \ '- действие: ' . (exists ? 'пароль, квота и гранты обновлены' : 'схема создана'),
        \ '',
        \ '## Дальше',
        \ '',
        \ '- `:LlamaOracleSchemaStatus` — проверить схему',
        \ '- `:LlamaOracleScripts <каталог>` — прочитать SQL-скрипты (следующий шаг)',
        \ '- `:LlamaOracleSchemaDrop! ' . name . '` — удалить схему',
        \ ])
  call llama#msg('llama: схема ' . name . ' готова; пароль в ' . rc.file)
endfunction

" :LlamaOracleSchemaDrop [name]  — показать план.
" :LlamaOracleSchemaDrop! [name] — удалить схему со всеми объектами.
function! llama#oracle#schema_drop(name, bang) abort
  let name = s:schema_arg(a:name)
  if !s:valid_schema_name(name)
    call llama#err('llama: недопустимое имя схемы: ' . name)
    return
  endif
  let reserved = ['SYS', 'SYSTEM', 'PDBADMIN', 'OUTLN', 'DBSNMP', 'APPQOSSYS',
        \ 'AUDSYS', 'CTXSYS', 'DVSYS', 'DVF', 'GSMADMIN_INTERNAL', 'GSMCATUSER',
        \ 'GSMUSER', 'LBACSYS', 'MDSYS', 'OJVMSYS', 'OLAPSYS', 'ORDSYS',
        \ 'ORDDATA', 'REMOTE_SCHEDULER_AGENT', 'SI_INFORMTN_SCHEMA', 'SYS$UMF',
        \ 'SYSBACKUP', 'SYSDG', 'SYSKM', 'SYSRAC', 'WMSYS', 'XDB', 'XS$NULL',
        \ 'ANONYMOUS', 'DBSFWUSER', 'DGPDB_INT', 'GGSHAREDCAP', 'GGSYS',
        \ 'GSMROOTUSER', 'MDDATA', 'VECSYS', 'DIP']
  if index(reserved, name) >= 0
    call llama#err('llama: схему ' . name . ' удалять запрещено')
    return
  endif
  let c = s:conf()
  if empty(c.connect)
    call llama#err('llama: нет подключения (oracle.env)')
    return
  endif
  let rc = s:restore_conf()
  let exists = s:schema_exists(name)
  if !exists
    call llama#msg('llama: схемы ' . name . ' нет')
    return
  endif
  if !a:bang
    call llama#ui#show_text('Oracle · удалить схему ' . name, [
          \ '# Oracle · удалить схему',
          \ '',
          \ '- схема: `' . name . '`',
          \ '- будет выполнено: `DROP USER "' . name . '" CASCADE;`',
          \ '- будут удалены все объекты схемы без возможности отмены',
          \ '',
          \ 'Выполнить: `:LlamaOracleSchemaDrop! ' . name . '`',
          \ ])
    return
  endif
  if !c.allow_write
    call llama#err('llama: запись запрещена. Разрешите LLAMA_ORACLE_ALLOW_WRITE=1 в oracle.env')
    return
  endif
  let ans = input('Удалить схему ' . name . ' со всеми объектами? Введите имя схемы: ')
  if toupper(trim(ans)) !=# name
    call llama#msg('llama: отменено')
    return
  endif
  call llama#msg('llama: удаляю схему ' . name . '…')
  let r = s:exec_sql('DROP USER "' . name . '" CASCADE;', {'csv': 0})
  if !r.ok
    call llama#ui#show_text('Oracle · ошибка удаления схемы ' . name, split(r.out, "\n"))
    call llama#err('llama: не удалось удалить схему ' . name)
    return
  endif
  if rc.user ==# name && filereadable(rc.file)
    call delete(rc.file)
  endif
  call llama#ui#show_text('Oracle · схема удалена', [
        \ '# Схема удалена',
        \ '',
        \ '- схема: `' . name . '`',
        \ '- `oracle-restore.env` ' . (rc.user ==# name ? 'удалён' : 'оставлен (другая схема)'),
        \ ])
  call llama#msg('llama: схема ' . name . ' удалена')
endfunction

" :LlamaOracleSchemaStatus — состояние отдельной схемы.
function! llama#oracle#schema_status() abort
  let rc = s:restore_conf()
  let c = s:conf()
  let L = [
        \ '# Oracle · отдельная схема',
        \ '',
        \ '- основное подключение: `' . s:safe_connect() . '`',
        \ '- запись: ' . (c.allow_write ? 'разрешена' : 'запрещена'),
        \ '- файл восстановления: `' . rc.file . '`'
        \ . (filereadable(rc.file) ? '' : ' (нет)'),
        \ '- схема по умолчанию: `' . rc.user . '`',
        \ '- tablespace: `' . rc.tablespace . '`',
        \ '- восстановительное подключение: `' . s:mask_connect(rc.connect) . '`',
        \ ]
  if empty(rc.connect)
    call extend(L, [
          \ '',
          \ 'Схема ещё не создана. Сначала:',
          \ '',
          \ '    :LlamaOracleSchemaCreate ' . rc.user,
          \ '    :LlamaOracleSchemaCreate! ' . rc.user,
          \ ])
    call llama#ui#show_text('Oracle · схема', L)
    return
  endif
  let row = s:query("SELECT username, TO_CHAR(created,'YYYY-MM-DD HH24:MI'), "
        \ . "default_tablespace, account_status FROM dba_users WHERE username = "
        \ . s:lit(rc.user))
  if len(row) < 2 || empty(row[1])
    call extend(L, [
          \ '',
          \ '❌ Пользователь `' . rc.user . '` не найден в базе.',
          \ '',
          \ 'Создать: `:LlamaOracleSchemaCreate! ' . rc.user . '`',
          \ ])
    call llama#ui#show_text('Oracle · схема', L)
    return
  endif
  let u = row[1]
  let nobj = s:scalar("SELECT COUNT(*) FROM dba_objects WHERE owner = " . s:lit(rc.user))
  let ninv = s:scalar("SELECT COUNT(*) FROM dba_objects WHERE owner = " . s:lit(rc.user)
        \ . " AND status = 'INVALID'")
  call extend(L, [
        \ '',
        \ '## Состояние',
        \ '',
        \ '- создана: ' . get(u, 1, '?'),
        \ '- статус: ' . get(u, 3, '?'),
        \ '- tablespace: ' . get(u, 2, '?'),
        \ '- объектов: ' . (empty(nobj) ? '?' : nobj),
        \ '- невалидных: ' . (empty(ninv) ? '?' : ninv),
        \ ])
  let types = s:query("SELECT object_type, COUNT(*) FROM dba_objects WHERE owner = "
        \ . s:lit(rc.user) . " GROUP BY object_type ORDER BY 2 DESC, 1")
  if len(types) > 1
    call extend(L, ['', '## Объекты', ''])
    for r in types[1:15]
      if len(r) >= 2
        call add(L, '- ' . r[0] . ': ' . r[1])
      endif
    endfor
  endif
  call extend(L, [
        \ '',
        \ '## Дальше',
        \ '',
        \ '- `:LlamaOracleSchemaCreate! ' . rc.user . '` — обновить пароль/гранты',
        \ '- `:LlamaOracleSchemaDrop! ' . rc.user . '` — удалить схему',
        \ ])
  call llama#ui#show_text('Oracle · схема ' . rc.user, L)
endfunction

" :LlamaOracleSchemaList — пользовательские схемы в PDB.
function! llama#oracle#schema_list() abort
  let rc = s:restore_conf()
  let rows = s:query("SELECT u.username, u.account_status, u.default_tablespace, "
        \ . "TO_CHAR(u.created,'YYYY-MM-DD'), "
        \ . "(SELECT COUNT(*) FROM dba_objects o WHERE o.owner = u.username) "
        \ . "FROM dba_users u WHERE u.oracle_maintained = 'N' ORDER BY u.username")
  let L = [
        \ '# Oracle · пользовательские схемы',
        \ '',
        \ '- подключение: `' . s:safe_connect() . '`',
        \ '- восстановительная схема: `' . rc.user . '`',
        \ '',
        \ '| схема | статус | tablespace | создана | объектов |',
        \ '|---|---|---|---|---|',
        \ ]
  if len(rows) < 2
    call add(L, '| — | — | — | — | — |')
  else
    for r in rows[1:]
      if len(r) < 5
        continue
      endif
      let mark = r[0] ==# rc.user ? ' *' : ''
      call add(L, '| `' . r[0] . '`' . mark . ' | ' . r[1] . ' | ' . r[2]
            \ . ' | ' . r[3] . ' | ' . r[4] . ' |')
    endfor
  endif
  call extend(L, [
        \ '',
        \ '`*` — схема, в которую плагин будет восстанавливать скрипты.',
        \ ])
  call llama#ui#show_text('Oracle · схемы', L)
endfunction

" ---------------------------------------------------------------- SQL scripts

" Классификация по заголовку файла. Содержимое в чат/вывод не печатается.
function! s:sql_class(t) abort
  let t = a:t
  if t =~? 'CREATE\s\+OR\s\+REPLACE\s\+\(EDITIONABLE\s\+\)\?PACKAGE\s\+BODY'
    return 'package_body'
  elseif t =~? 'CREATE\s\+OR\s\+REPLACE\s\+\(EDITIONABLE\s\+\)\?PACKAGE\>'
    return 'package_spec'
  elseif t =~? 'CREATE\s\+OR\s\+REPLACE\s\+\(EDITIONABLE\s\+\)\?TYPE'
    return 'type'
  elseif t =~? 'CREATE\s\+TABLE' || t =~? 'pkg_MetaData'
    return 'table'
  elseif t =~? 'CREATE\s\+SEQUENCE'
    return 'sequence'
  elseif t =~? 'CREATE\s\+OR\s\+REPLACE\s\+\(FORCE\s\+\)\?VIEW'
    return 'view'
  elseif t =~? 'CREATE\s\+\(UNIQUE\s\+\)\?INDEX'
    return 'index'
  elseif t =~? 'CREATE\s\+OR\s\+REPLACE\s\+\(EDITIONABLE\s\+\)\?TRIGGER'
    return 'trigger'
  elseif t =~? 'CREATE\s\+OR\s\+REPLACE\s\+\(EDITIONABLE\s\+\)\?PROCEDURE'
    return 'procedure'
  elseif t =~? 'CREATE\s\+OR\s\+REPLACE\s\+\(EDITIONABLE\s\+\)\?FUNCTION'
    return 'function'
  elseif t =~? 'CREATE\s\+OR\s\+REPLACE\s\+\(PUBLIC\s\+\)\?SYNONYM'
    return 'synonym'
  elseif t =~? '\<GRANT\s\+'
    return 'grant'
  elseif t =~? '\<\(INSERT\s\+INTO\|MERGE\s\+INTO\|DELETE\s\+FROM\)\>'
        \ || t =~? '\<UPDATE\s\+\w\+\s\+SET\>'
    return 'data'
  elseif t =~? '\<\(DECLARE\|BEGIN\)\>'
    return 'plsql'
  endif
  return 'unknown'
endfunction

function! s:sql_priority(class) abort
  let p = {
        \ 'package_spec': 10,
        \ 'type': 20,
        \ 'sequence': 30,
        \ 'table': 40,
        \ 'index': 50,
        \ 'view': 60,
        \ 'package_body': 70,
        \ 'procedure': 80,
        \ 'function': 90,
        \ 'trigger': 100,
        \ 'synonym': 110,
        \ 'grant': 120,
        \ 'plsql': 130,
        \ 'data': 140,
        \ 'unknown': 150,
        \ }
  return get(p, a:class, 150)
endfunction

function! s:plan_cmp(a, b) abort
  if a:a.prio != a:b.prio
    return a:a.prio - a:b.prio
  endif
  return a:a.rel ==# a:b.rel ? 0 : (a:a.rel ># a:b.rel ? 1 : -1)
endfunction

function! s:sql_scripts_dir(root) abort
  let dir = a:root . '/.llama/oracle'
  if !isdirectory(dir)
    call mkdir(dir, 'p')
  endif
  return dir
endfunction

" :LlamaOracleScripts [dir] — инвентаризация SQL-скриптов.
" Читает заголовки файлов и пишет .llama/oracle/scripts.tsv + scripts.md.
" Ничего не выполняет в Oracle и не печатает содержимое скриптов.
function! llama#oracle#scripts(dir) abort
  let root = empty(trim(a:dir)) ? llama#context#root() : simplify(expand(a:dir))
  if !isdirectory(root)
    call llama#err('llama: каталог не найден: ' . root)
    return
  endif
  let excludes = [
        \ '-not -path "*/.llama/*"',
        \ '-not -path "*/.git/*"',
        \ '-not -path "*/node_modules/*"',
        \ '-not -path "*/.cache/*"',
        \ '-not -path "*/build/*"',
        \ '-not -path "*/Objs/*"',
        \ ]
  let cmd = 'find ' . shellescape(root) . ' -type f -iname "*.sql" '
        \ . join(excludes, ' ') . ' 2>/dev/null'
  call llama#msg('llama: читаю список SQL-скриптов в ' . root . '…')
  let files = systemlist(cmd)
  if v:shell_error != 0
    call llama#err('llama: find завершился с ошибкой (код ' . v:shell_error . ')')
    return
  endif
  if empty(files)
    call llama#err('llama: SQL-скрипты не найдены в ' . root)
    return
  endif
  call sort(files)

  let entries = []
  let seen = {}
  let counts = {}
  let topdirs = {}
  let mssql_count = 0
  let dup_count = 0
  let risk_count = 0
  let inc_count = 0
  let subst_count = 0
  let read_errors = []

  for f in files
    try
      let all = readfile(f)
    catch
      call add(read_errors, fnamemodify(f, ':t') . ': ' . v:exception)
      continue
    endtry
    let head = join(all[:159], "\n")
    let t = substitute(head, '\s\+', ' ', 'g')
    let class = s:sql_class(t)
    let rel = substitute(f, '^' . escape(root, '\') . '/', '', '')
    let is_mssql = f =~? '/MSSQL/'
    let sha = sha256(join(all, "\n"))
    let dup_of = ''
    if !is_mssql && !empty(sha)
      if has_key(seen, sha)
        let dup_of = seen[sha]
      else
        let seen[sha] = rel
      endif
    endif
    let risky = head =~? '\(DROP\s\+\(TABLE\|USER\|SCHEMA\)\|TRUNCATE\s\+TABLE\|DELETE\s\+FROM\)'
    let inc = head =~# '^\s*@[A-Za-z0-9_./\\-]'
    let subst = head =~# '&&[A-Za-z_]'
    let has_exit = head =~? '^\s*EXIT\>'
    let has_connect = head =~? '^\s*CONNECT\s'
    if is_mssql
      let mssql_count += 1
    endif
    if !empty(dup_of)
      let dup_count += 1
    endif
    if risky | let risk_count += 1 | endif
    if inc | let inc_count += 1 | endif
    if subst | let subst_count += 1 | endif
    let counts[class] = get(counts, class, 0) + 1
    let parts = split(rel, '/')
    let top = len(parts) > 2 ? join(parts[:1], '/') : get(parts, 0, '(root)')
    let topdirs[top] = get(topdirs, top, 0) + 1
    call add(entries, {
          \ 'prio': s:sql_priority(class),
          \ 'class': class,
          \ 'rel': rel,
          \ 'bytes': getfsize(f),
          \ 'mssql': is_mssql,
          \ 'dup_of': dup_of,
          \ 'risky': risky,
          \ 'include': inc,
          \ 'subst': subst,
          \ 'exit': has_exit,
          \ 'connect': has_connect,
          \ })
  endfor

  call sort(entries, function('s:plan_cmp'))
  let plan = filter(copy(entries), '!v:val.mssql && empty(v:val.dup_of)')
  let dir = s:sql_scripts_dir(root)
  let tsv = dir . '/scripts.tsv'
  let md = dir . '/scripts.md'

  let lines = ['priority	class	bytes	mssql	dup_of	risky	include	subst	exit	connect	path']
  for e in entries
    call add(lines, join([
          \ e.prio,
          \ e.class,
          \ e.bytes,
          \ e.mssql ? 'mssql' : '',
          \ e.dup_of,
          \ e.risky ? 'risk' : '',
          \ e.include ? 'include' : '',
          \ e.subst ? 'subst' : '',
          \ e.exit ? 'exit' : '',
          \ e.connect ? 'connect' : '',
          \ e.rel,
          \ ], "\t"))
  endfor
  call writefile(lines, tsv)

  let classes = sort(keys(counts))
  let L = [
        \ '# Oracle · SQL-скрипты',
        \ '',
        \ '- каталог: `' . root . '`',
        \ '- найдено файлов: ' . len(files),
        \ '- в плане: ' . len(plan) . ' (без MSSQL и без точных дублей)',
        \ '- MSSQL: ' . mssql_count,
        \ '- точных дублей: ' . dup_count,
        \ '- с DROP/TRUNCATE/DELETE: ' . risk_count,
        \ '- с `@`-включениями: ' . inc_count,
        \ '- с `&&`-переменными: ' . subst_count,
        \ '- инвентаризация: `' . tsv . '`',
        \ '- отчёт: `' . md . '`',
        \ '',
        \ '## Классы',
        \ '',
        \ '| класс | файлов |',
        \ '|---|---|',
        \ ]
  for c in classes
    call add(L, '| `' . c . '` | ' . counts[c] . ' |')
  endfor
  call extend(L, ['', '## Каталоги', '', '| каталог | файлов |', '|---|---|'])
  for d in sort(keys(topdirs))
    call add(L, '| `' . d . '` | ' . topdirs[d] . ' |')
  endfor
  call extend(L, [
        \ '',
        \ '## План (первые 80)',
        \ '',
        \ '| # | класс | файл |',
        \ '|---|---|---|',
        \ ])
  let i = 0
  for e in plan[:79]
    let i += 1
    call add(L, '| ' . i . ' | `' . e.class . '` | `' . e.rel . '` |')
  endfor
  if len(plan) > 80
    call add(L, '| … | … | ещё ' . (len(plan) - 80) . ' |')
  endif
  if !empty(read_errors)
    call extend(L, ['', '## Ошибки чтения', ''])
    for e in read_errors[:19]
      call add(L, '- ' . e)
    endfor
  endif
  call extend(L, [
        \ '',
        \ '## Дальше',
        \ '',
        \ '- схема: `:LlamaOracleSchemaCreate! ' . s:restore_conf().user . '`',
        \ '- план выполнения: `:LlamaOracleRestore` (только показывает)',
        \ '- выполнить: `:LlamaOracleRestore!` (после подтверждения)',
        \ ])
  call writefile(L, md)
  call llama#ui#show_text('Oracle · SQL-скрипты', L)
  call llama#msg('llama: найдено ' . len(files) . ' SQL, в плане ' . len(plan)
        \ . '; отчёт ' . md)
endfunction

" ---------------------------------------------------------------- restore run

" Выполнение построенного плана в отдельной схеме.
" По умолчанию — только показ плана; с bang — выполнение после подтверждения.
" Содержимое SQL-файлов читает плагин, в чат/вывод оно не печатается.

function! s:restore_log_path(root) abort
  return s:sql_scripts_dir(a:root) . '/restore.log'
endfunction

function! s:restore_report_path(root) abort
  return s:sql_scripts_dir(a:root) . '/restore.md'
endfunction

function! s:count_matches(text, pat) abort
  let n = 0
  let pos = 0
  while 1
    let start = match(a:text, a:pat, pos)
    if start < 0
      break
    endif
    let end = matchend(a:text, a:pat, start)
    let n += 1
    let pos = end > start ? end : start + 1
  endwhile
  return n
endfunction

" Значения &&-переменных. Для tablespace-переменных MaxBill по умолчанию
" подставляется tablespace восстанавливаемой схемы.
function! s:restore_defines(rc) abort
  let d = {
        \ 'TS_USAGE_INDX': a:rc.tablespace,
        \ 'TS_USAGE_TAB': a:rc.tablespace,
        \ 'TS_DBO_TAB': a:rc.tablespace,
        \ }
  let extra = get(g:, 'llama_oracle_restore_defines', {})
  if type(extra) == type({})
    for [k, v] in items(extra)
      if type(v) == type('')
        let d[toupper(k)] = v
      else
        let d[toupper(k)] = string(v)
      endif
    endfor
  endif
  return d
endfunction

" Жёсткие DBO./USAGE. в скриптах перенаправляются в restore-схему.
" Отключить можно через g:llama_oracle_restore_schema_map.
function! s:schema_remap(rc) abort
  let map = {'DBO': a:rc.user, 'USAGE': a:rc.user}
  let extra = get(g:, 'llama_oracle_restore_schema_map', {})
  if type(extra) == type({})
    call extend(map, extra)
  endif
  let out = {}
  for [from, to] in items(map)
    let f = toupper(trim(from))
    let t = toupper(trim(to))
    if !empty(f) && !empty(t) && f !=# t
      let out[f] = t
    endif
  endfor
  return out
endfunction

" Подставляет &&VAR / &VAR. SQL*Plus подставляет их и внутри строк, поэтому
" используем C-level substitute(), а не посимвольный разбор (он был O(n²)
" на больших однострочных скриптах).
function! s:rewrite_defines(text, defines, stats) abort
  if stridx(a:text, '&') < 0
    return a:text
  endif
  let pat = '&&\?[A-Za-z_][A-Za-z0-9_$#]*'
  let total = s:count_matches(a:text, pat)
  let text = a:text
  for [k, v] in items(a:defines)
    let text = substitute(text,
          \ '&&\?\c\<' . escape(k, '\.$*^~[]') . '\>',
          \ escape(v, '\&'), 'g')
  endfor
  let miss = 0
  let pos = 0
  while 1
    let m = matchstrpos(text, pat, pos)
    if m[0] ==# ''
      break
    endif
    let key = substitute(toupper(m[0]), '^&&\?', '', '')
    let a:stats.missing[key] = 1
    let miss += 1
    let pos = m[2]
  endwhile
  let a:stats.subst += total - miss
  return text
endfunction

" Убирает SQL*Plus-директивы, которые мешают безопасному пакетному запуску:
" CONNECT/EXIT/SPOOL/HOST/ACCEPT и т.п. @-включения не поддерживаются.
function! s:strip_directives(text, stats) abort
  let out = []
  for line in split(a:text, "\n", 1)
    let l = trim(line)
    let drop = 0
    if l =~? '^\s*\(CONNECT\|CONN\)\>'
      let drop = 1
    elseif l =~? '^\s*\(EXIT\|QUIT\)\>'
      let drop = 1
    elseif l =~? '^\s*\(SPOOL\|HOST\|ACCEPT\|PAUSE\)\>'
      if l =~? '^\s*ACCEPT\>'
        let a:stats.accepts += 1
      endif
      let drop = 1
    elseif l =~? '^\s*[!$]'
      let drop = 1
    elseif l =~? '^\s*\(WHENEVER\|DEFINE\)\>'
      let drop = 1
    elseif l =~? '^\s*SET\s\+DEFINE\>'
      let drop = 1
    elseif l =~# '^\s*@@\?\S' || l =~? '^\s*START\s'
      let a:stats.includes += 1
      let drop = 1
    endif
    if drop
      let a:stats.stripped += 1
      continue
    endif
    call add(out, line)
  endfor
  return join(out, "\n")
endfunction

function! s:prepare_script(root, rel, defines, smap) abort
  let root = simplify(a:root)
  let full = simplify(root . '/' . a:rel)
  if stridx(full, root . '/') != 0
    return {'ok': 0, 'kind': 'read', 'reason': 'путь вне каталога: ' . a:rel}
  endif
  if !filereadable(full)
    return {'ok': 0, 'kind': 'read', 'reason': 'файл не читается: ' . a:rel}
  endif
  try
    let text = substitute(join(readfile(full), "\n"), '\r', '', 'g')
  catch
    return {'ok': 0, 'kind': 'read', 'reason': 'ошибка чтения ' . a:rel . ': ' . v:exception}
  endtry
  let st = {'subst': 0, 'missing': {}, 'rewrite': 0,
        \ 'stripped': 0, 'includes': 0, 'accepts': 0}
  let text = s:rewrite_defines(text, a:defines, st)
  for [from, to] in items(a:smap)
    let pat = '\c\<' . escape(from, '\.$*^~[]') . '\s*\.'
    let n = s:count_matches(text, pat)
    if n > 0
      let st.rewrite += n
      let text = substitute(text, pat, toupper(to) . '.', 'g')
    endif
  endfor
  let text = s:strip_directives(text, st)
  if st.accepts > 0
    return {'ok': 0, 'kind': 'include', 'stats': st,
          \ 'reason': 'интерактивный ACCEPT — нужен ручной запуск'}
  endif
  if st.includes > 0
    return {'ok': 0, 'kind': 'include', 'stats': st,
          \ 'reason': '@-включение — нужен ручной запуск'}
  endif
  if !empty(st.missing)
    return {'ok': 0, 'kind': 'missing', 'stats': st,
          \ 'vars': sort(keys(st.missing)),
          \ 'reason': 'нет значений: ' . join(sort(keys(st.missing)), ', ')}
  endif
  let body = substitute(text, '--[^\n]*', '', 'g')
  if empty(trim(body))
    return {'ok': 0, 'kind': 'empty', 'stats': st,
          \ 'reason': 'пустой после очистки'}
  endif
  return {'ok': 1, 'sql': text, 'stats': st, 'full': full}
endfunction

function! s:load_plan(root) abort
  let tsv = s:sql_scripts_dir(a:root) . '/scripts.tsv'
  if !filereadable(tsv)
    return []
  endif
  let rows = readfile(tsv)
  if empty(rows) || rows[0] !~# '^priority\t'
    return []
  endif
  let out = []
  for line in rows[1:]
    let f = split(line, "\t", 1)
    if len(f) < 11 || empty(f[10])
      continue
    endif
    if !empty(f[3]) || !empty(f[4])
      continue
    endif
    call add(out, {
          \ 'prio': str2nr(f[0]),
          \ 'class': f[1],
          \ 'bytes': str2nr(f[2]),
          \ 'risky': f[5] ==# 'risk',
          \ 'include': f[6] ==# 'include',
          \ 'subst': f[7] ==# 'subst',
          \ 'path': f[10],
          \ })
  endfor
  return out
endfunction

function! s:restore_classes() abort
  let a = get(g:, 'llama_oracle_restore_classes', [])
  if type(a) == type('')
    let a = split(a, ',')
  endif
  if type(a) != type([])
    return []
  endif
  return map(copy(a), 'tolower(trim(v:val))')
endfunction

function! s:build_restore_plan(root, rc) abort
  let entries = s:load_plan(a:root)
  let defines = s:restore_defines(a:rc)
  let smap = s:schema_remap(a:rc)
  let allowed = s:restore_classes()
  let allow_risky = get(g:, 'llama_oracle_restore_risky', 0)
  let max = get(g:, 'llama_oracle_restore_max', 0)
  let counts = {'total': len(entries), 'ready': 0, 'class': 0, 'risky': 0,
        \ 'include': 0, 'missing': 0, 'empty': 0, 'read': 0,
        \ 'subst': 0, 'rewrite': 0, 'truncated': 0}
  let vars = {}
  let items = []
  for e in entries
    if max > 0 && len(items) >= max
      let counts.truncated = 1
      break
    endif
    let item = extend(copy(e), {'status': 'skip', 'reason': '',
          \ 'vars': [], 'stats': {}, 'sql': '', 'full': ''})
    if !empty(allowed) && index(allowed, tolower(e.class)) < 0
      let counts.class += 1
      let item.reason = 'класс `' . e.class . '` исключён'
    elseif e.risky && !allow_risky
      let counts.risky += 1
      let item.reason = 'DROP/TRUNCATE/DELETE (включить: `g:llama_oracle_restore_risky=1`)'
    else
      let p = s:prepare_script(a:root, e.path, defines, smap)
      if p.ok
        let item.sql = p.sql
        let item.stats = p.stats
        let item.full = p.full
        let item.status = 'ready'
        let counts.ready += 1
        let counts.subst += p.stats.subst
        let counts.rewrite += p.stats.rewrite
      else
        let kind = get(p, 'kind', 'empty')
        if kind ==# 'missing'
          let counts.missing += 1
          for v in p.vars
            let vars[v] = 1
          endfor
        elseif kind ==# 'include'
          let counts.include += 1
        elseif kind ==# 'read'
          let counts.read += 1
        else
          let counts.empty += 1
        endif
        let item.reason = p.reason
      endif
    endif
    call add(items, item)
  endfor
  return {'items': items, 'counts': counts, 'vars': sort(keys(vars)),
        \ 'defines': defines, 'smap': smap, 'classes': allowed}
endfunction

function! s:restore_plan_lines(root, rc, plan) abort
  let c = a:plan.counts
  let L = [
        \ '# Oracle · восстановление',
        \ '',
        \ '- каталог: `' . a:root . '`',
        \ '- схема: `' . a:rc.user . '`',
        \ '- подключение: `' . s:mask_connect(a:rc.connect) . '`',
        \ '- инвентаризация: `' . s:sql_scripts_dir(a:root) . '/scripts.tsv`',
        \ '',
        \ '## План',
        \ '',
        \ '- всего в инвентаризации: ' . c.total,
        \ '- готово к выполнению: ' . c.ready,
        \ '- пропущено (DROP/TRUNCATE/DELETE): ' . c.risky,
        \ '- пропущено (@/ACCEPT): ' . c.include,
        \ '- пропущено (нет значений `&&`): ' . c.missing,
        \ '- пропущено (пустые/нечитаемые): ' . (c.empty + c.read),
        \ '- пропущено (класс исключён): ' . c.class,
        \ '- подстановок `&`: ' . c.subst,
        \ '- переименований схем: ' . c.rewrite,
        \ ]
  if get(c, 'truncated', 0)
    call add(L, '- ограничение: `g:llama_oracle_restore_max=' . get(g:, 'llama_oracle_restore_max', 0) . '`')
  endif
  if !empty(a:plan.smap)
    call extend(L, ['', '## Переименование схем', ''])
    for [from, to] in items(a:plan.smap)
      call add(L, '- `' . from . '.` → `' . to . '.`')
    endfor
  endif
  if !empty(a:plan.classes)
    call extend(L, ['', '- классы: ' . join(a:plan.classes, ', ')])
  endif
  if !empty(a:plan.vars)
    call extend(L, ['', '## Неизвестные `&&`-переменные', ''])
    for v in a:plan.vars[:39]
      call add(L, '- `' . v . '`')
    endfor
    call extend(L, ['',
          \ 'Добавьте значения в `g:llama_oracle_restore_defines`, например:',
          \ '',
          \ '```vim',
          \ "let g:llama_oracle_restore_defines = {'" . a:plan.vars[0] . "': 'VALUE'}",
          \ '```'])
  endif
  call extend(L, ['', '## Файлы', '', '| # | класс | статус | файл |', '|---|---|---|---|'])
  let i = 0
  for item in a:plan.items[:39]
    let i += 1
    let st = item.status ==# 'ready' ? 'готов' : 'пропуск: ' . item.reason
    call add(L, '| ' . i . ' | `' . item.class . '` | ' . st . ' | `' . item.path . '` |')
  endfor
  if len(a:plan.items) > 40
    call add(L, '| … | … | … | ещё ' . (len(a:plan.items) - 40) . ' |')
  endif
  return L
endfunction

function! s:error_lines(out) abort
  let e = []
  for line in split(a:out, "\n")
    let l = substitute(line, '\r$', '', '')
    if l =~# '\v(^|\s)(ORA-|SP2-|PLS-|TNS-)'
      call add(e, trim(l))
      if len(e) >= 20
        break
      endif
    endif
  endfor
  return e
endfunction

function! s:run_restore_script(connect, sql, cwd, timeout) abort
  let lines = [
        \ 'SET DEFINE OFF',
        \ 'SET SERVEROUTPUT ON SIZE UNLIMITED FORMAT WRAPPED',
        \ 'SET FEEDBACK OFF',
        \ 'SET VERIFY OFF',
        \ 'SET ECHO OFF',
        \ 'SET SQLBLANKLINES ON',
        \ 'SET PAGESIZE 50000',
        \ 'SET LINESIZE 32767',
        \ 'SET LONG 1000000',
        \ 'SET LONGCHUNKSIZE 1000000',
        \ 'SET TRIMOUT ON',
        \ 'SET TRIMSPOOL ON',
        \ 'SET TAB OFF',
        \ 'WHENEVER SQLERROR CONTINUE',
        \ 'WHENEVER OSERROR CONTINUE',
        \ 'CONNECT ' . a:connect,
        \ ]
  call extend(lines, split(a:sql, "\n", 1))
  call add(lines, 'EXIT')
  let cmd = 'cd ' . shellescape(a:cwd) . ' && timeout ' . a:timeout
        \ . ' sqlplus -S -L /nolog 2>&1'
  let t0 = reltime()
  let out = system(cmd, join(lines, "\n") . "\n")
  let rc = v:shell_error
  let elapsed = reltimefloat(reltime(t0))
  let errs = s:error_lines(out)
  if rc == 124
    call add(errs, 'таймаут ' . a:timeout . ' c')
  elseif rc != 0
    call add(errs, 'код shell ' . rc)
  endif
  return {'ok': (rc == 0 && empty(errs)), 'out': out, 'errs': errs,
        \ 'rc': rc, 'elapsed': elapsed}
endfunction

function! s:restore_progress(i, n, rel) abort
  if a:i == 1 || a:i == a:n || a:i % 10 == 0
    call llama#msg(printf('llama: restore %d/%d %s', a:i, a:n, a:rel))
  endif
endfunction

" Компиляция невалидных объектов в restore-схеме.
function! s:compile_schema(name) abort
  let rc = s:restore_conf()
  if empty(rc.connect)
    return {'ok': 0, 'out': '', 'errs': ['нет restore-подключения'], 'invalid': []}
  endif
  let timeout = get(g:, 'llama_oracle_restore_compile_timeout', 300)
  let sql = "BEGIN DBMS_UTILITY.COMPILE_SCHEMA(schema => " . s:lit(a:name)
        \ . ", compile_all => FALSE); END;"
  let r = s:exec_sql_as(rc.connect, sql, {'csv': 0, 'timeout': timeout})
  let invalid = s:query("SELECT object_type, object_name FROM dba_objects WHERE owner = "
        \ . s:lit(a:name) . " AND status = 'INVALID' ORDER BY object_type, object_name")
  return {'ok': r.ok, 'out': r.out, 'errs': s:error_lines(r.out), 'invalid': invalid}
endfunction

" :LlamaOracleCompile[!] [name] — компиляция невалидных объектов.
function! llama#oracle#compile(name, bang) abort
  let name = empty(trim(a:name)) ? s:restore_conf().user : toupper(trim(a:name))
  if !s:valid_schema_name(name)
    call llama#err('llama: недопустимое имя схемы: ' . name)
    return
  endif
  let rc = s:restore_conf()
  if empty(rc.connect)
    call llama#err('llama: restore-схема не создана (:LlamaOracleSchemaCreate!)')
    return
  endif
  if name !=# rc.user
    call llama#err('llama: компилировать можно только restore-схему ' . rc.user)
    return
  endif
  if !s:schema_exists(name)
    call llama#err('llama: схемы ' . name . ' нет')
    return
  endif
  if !a:bang
    call llama#ui#show_text('Oracle · компиляция ' . name, [
          \ '# Oracle · компиляция',
          \ '',
          \ '- схема: `' . name . '`',
          \ '- будет выполнено:',
          \ '',
          \ '```sql',
          \ "BEGIN DBMS_UTILITY.COMPILE_SCHEMA(schema => '" . name . "', compile_all => FALSE); END;",
          \ '```',
          \ '',
          \ 'Выполнить: `:LlamaOracleCompile! ' . name . '`',
          \ ])
    return
  endif
  if !s:conf().allow_write
    call llama#err('llama: запись запрещена. Разрешите LLAMA_ORACLE_ALLOW_WRITE=1 в oracle.env')
    return
  endif
  if input('Скомпилировать невалидные объекты в ' . name . '? (y/N) ') !~? '^\s*y'
    call llama#msg('llama: отменено')
    return
  endif
  call llama#msg('llama: компилирую объекты в ' . name . '…')
  let comp = s:compile_schema(name)
  let ninv = len(comp.invalid) > 0 ? len(comp.invalid) - 1 : 0
  let L = [
        \ '# Oracle · компиляция',
        \ '',
        \ '- схема: `' . name . '`',
        \ '- результат: ' . (comp.ok ? '✅' : '⚠ с ошибками'),
        \ '- невалидных: ' . ninv,
        \ ]
  if !empty(comp.errs)
    call extend(L, ['', '## Ошибки', ''])
    for e in comp.errs[:19]
      call add(L, '- `' . e . '`')
    endfor
  endif
  if ninv > 0
    call extend(L, ['', '## Невалидные объекты', '', '| тип | объект |', '|---|---|'])
    for r in comp.invalid[1:40]
      if len(r) >= 2
        call add(L, '| `' . r[0] . '` | `' . r[1] . '` |')
      endif
    endfor
  endif
  call llama#ui#show_text('Oracle · компиляция ' . name, L)
  call llama#msg('llama: компиляция завершена, невалидных: ' . ninv)
endfunction

" :LlamaOracleRestore [dir]  — показать план выполнения.
" :LlamaOracleRestore! [dir] — выполнить план в restore-схеме.
function! llama#oracle#restore(dir, bang) abort
  let root = empty(trim(a:dir)) ? llama#context#root() : simplify(expand(a:dir))
  if !isdirectory(root)
    call llama#err('llama: каталог не найден: ' . root)
    return
  endif
  let c = s:conf()
  let rc = s:restore_conf()
  if empty(rc.connect)
    call llama#err('llama: restore-схема не создана. Сначала :LlamaOracleSchemaCreate!')
    return
  endif
  if !executable('sqlplus')
    call llama#err('llama: sqlplus не найден в PATH')
    return
  endif
  let tsv = s:sql_scripts_dir(root) . '/scripts.tsv'
  if !filereadable(tsv)
    call llama#oracle#scripts(root)
  endif
  if !filereadable(tsv)
    call llama#err('llama: нет инвентаризации; выполните :LlamaOracleScripts ' . root)
    return
  endif
  let plan = s:build_restore_plan(root, rc)
  if empty(plan.items)
    call llama#err('llama: в плане нет файлов (проверьте инвентаризацию)')
    return
  endif
  let L = s:restore_plan_lines(root, rc, plan)
  if !a:bang
    call extend(L, [
          \ '',
          \ 'Выполнить: `:LlamaOracleRestore! ' . root . '`',
          \ ])
    try
      call writefile(L, s:restore_report_path(root))
    catch
      call llama#err('llama: не удалось записать отчёт: ' . v:exception)
    endtry
    call llama#ui#show_text('Oracle · восстановление (план)', L)
    return
  endif
  if !c.allow_write
    call llama#err('llama: запись запрещена. Разрешите LLAMA_ORACLE_ALLOW_WRITE=1 в oracle.env')
    return
  endif
  if !s:schema_exists(rc.user)
    call llama#err('llama: схемы ' . rc.user . ' нет. Создайте: :LlamaOracleSchemaCreate! ' . rc.user)
    return
  endif
  if plan.counts.ready == 0
    call extend(L, ['', '❌ Нет файлов, готовых к выполнению.'])
    call llama#ui#show_text('Oracle · восстановление', L)
    call llama#err('llama: нечего выполнять')
    return
  endif
  let nrisk = len(filter(copy(plan.items),
        \ 'v:val.status ==# "ready" && v:val.risky'))
  let ans = input('Выполнить ' . plan.counts.ready . ' скриптов в схеме '
        \ . rc.user . '? (y/N) ')
  if ans !~? '^\s*y'
    call llama#msg('llama: отменено')
    return
  endif
  if nrisk > 0
    let ans2 = input('В плане ' . nrisk
          \ . ' файлов с DROP/TRUNCATE/DELETE. Введите yes для продолжения: ')
    if ans2 !=# 'yes'
      call llama#msg('llama: отменено (рискованные операторы)')
      return
    endif
  endif
  let timeout = get(g:, 'llama_oracle_restore_timeout', 120)
  if timeout <= 0
    let timeout = 120
  endif
  let start = reltime()
  let log = [
        \ '# llama.vim · restore ' . strftime('%Y-%m-%d %H:%M:%S'),
        \ '# каталог: ' . root,
        \ '# схема: ' . rc.user,
        \ '# подключение: ' . s:mask_connect(rc.connect),
        \ '# план: ' . plan.counts.ready . ' файлов',
        \ '']
  let ok = 0
  let fail = 0
  let done = 0
  let interrupted = 0
  let failures = []
  try
    for item in plan.items
      if item.status !=# 'ready'
        call add(log, '- SKIP `' . item.path . '` — ' . item.reason)
        continue
      endif
      let done += 1
      call s:restore_progress(done, plan.counts.ready, item.path)
      let r = s:run_restore_script(rc.connect, item.sql,
            \ fnamemodify(item.full, ':h'), timeout)
      if r.ok
        let ok += 1
        call add(log, printf('- OK `%s` (%.1f c)', item.path, r.elapsed))
      else
        let fail += 1
        call add(failures, {'path': item.path, 'errs': r.errs, 'rc': r.rc})
        call add(log, printf('- FAIL `%s` (код %d, %.1f c)', item.path, r.rc, r.elapsed))
        for e in r.errs
          call add(log, '  - ' . e)
        endfor
      endif
    endfor
  catch /^Vim:Interrupt$/
    let interrupted = 1
    call llama#err('llama: восстановление прервано пользователем')
  endtry
  let elapsed = reltimefloat(reltime(start))
  call add(log, '')
  call add(log, printf('# итог: ok=%d fail=%d, %.1f c', ok, fail, elapsed))
  let logf = s:restore_log_path(root)
  try
    call writefile(log, logf)
    call setfperm(logf, 'rw-------')
  catch
    call llama#err('llama: не удалось записать лог ' . logf . ': ' . v:exception)
  endtry

  let comp = {'ok': 0, 'errs': [], 'invalid': []}
  if done > 0 && !interrupted
    call llama#msg('llama: компилирую невалидные объекты в ' . rc.user . '…')
    let comp = s:compile_schema(rc.user)
  endif
  let ninv = len(comp.invalid) > 0 ? len(comp.invalid) - 1 : 0

  let R = [
        \ '# Oracle · восстановление',
        \ '',
        \ '- каталог: `' . root . '`',
        \ '- схема: `' . rc.user . '`',
        \ '- подключение: `' . s:mask_connect(rc.connect) . '`',
        \ '- план: ' . plan.counts.ready,
        \ '- выполнено: ✅ ' . ok,
        \ '- ошибок: ' . (fail > 0 ? '❌ ' . fail : '0'),
        \ '- пропущено: ' . (plan.counts.risky + plan.counts.include
        \     + plan.counts.missing + plan.counts.empty + plan.counts.read
        \     + plan.counts.class),
        \ '- время: ' . printf('%.1f c', elapsed),
        \ '- лог: `' . logf . '`',
        \ '- отчёт: `' . s:restore_report_path(root) . '`',
        \ ]
  if interrupted
    call add(R, '- ⚠ выполнение прервано')
  endif
  if plan.counts.risky > 0 && !get(g:, 'llama_oracle_restore_risky', 0)
    call extend(R, ['',
          \ 'Файлы с DROP/TRUNCATE/DELETE пропущены. Для включения:',
          \ '`let g:llama_oracle_restore_risky = 1` (потребуется ввести `yes`).'])
  endif
  if plan.counts.missing > 0
    call extend(R, ['',
          \ 'Часть файлов пропущена из-за неизвестных `&&`-переменных: '
          \ . join(plan.vars, ', ')])
  endif
  if !empty(comp.errs)
    call extend(R, ['', '## Компиляция: ошибки', ''])
    for e in comp.errs[:19]
      call add(R, '- `' . e . '`')
    endfor
  endif
  call extend(R, ['', '## Невалидные объекты', '',
        \ '- после компиляции: ' . ninv])
  if ninv > 0
    call extend(R, ['', '| тип | объект |', '|---|---|'])
    for r in comp.invalid[1:40]
      if len(r) >= 2
        call add(R, '| `' . r[0] . '` | `' . r[1] . '` |')
      endif
    endfor
  endif
  if !empty(failures)
    call extend(R, ['', '## Ошибки выполнения', ''])
    for f in failures[:39]
      call add(R, '### `' . f.path . '`')
      for e in f.errs
        call add(R, '- `' . e . '`')
      endfor
      call add(R, '')
    endfor
    if len(failures) > 40
      call add(R, '… ещё ' . (len(failures) - 40) . ' файлов с ошибками (см. лог).')
    endif
  endif
  let repf = s:restore_report_path(root)
  try
    call writefile(R, repf)
  catch
    call llama#err('llama: не удалось записать отчёт ' . repf . ': ' . v:exception)
  endtry
  call llama#ui#show_text('Oracle · восстановление', R)
  call llama#msg('llama: restore: ok=' . ok . ', fail=' . fail
        \ . ', невалидных=' . ninv . '; отчёт ' . repf)
endfunction
