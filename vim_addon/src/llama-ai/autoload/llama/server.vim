" llama#server#... — управление локальным llama-server (только 127.0.0.1).
" Никаких внешних сетевых вызовов здесь нет: только curl на localhost.

let s:root = expand('<sfile>:p:h:h:h')
let s:queue = []
let s:starting = 0
let s:start_out = ''
let s:health = {'time': [], 'ok': 0}

function! s:ctl() abort
  return get(g:, 'llama_ctl', s:root . '/bin/llama-server-ctl')
endfunction

function! llama#server#health() abort
  if !empty(s:health.time) && reltimefloat(reltime(s:health.time)) < 2.0
    return s:health.ok
  endif
  let url = llama#cfg().url . '/health'
  let out = system('curl -sf --max-time 2 ' . shellescape(url) . ' 2>/dev/null')
  let ok = (v:shell_error == 0 && out =~# '"status"')
  let s:health = {'time': reltime(), 'ok': ok}
  return ok
endfunction

function! llama#server#reset_health() abort
  let s:health = {'time': [], 'ok': 0}
endfunction

function! s:run_queue() abort
  let q = s:queue
  let s:queue = []
  for item in q
    try
      call item.ok()
    catch
      call llama#msg('llama: ошибка в отложенном действии: ' . v:exception, 'ErrorMsg')
    endtry
  endfor
endfunction

function! s:run_fail(msg) abort
  let q = s:queue
  let s:queue = []
  for item in q
    if type(item.fail) == v:t_func
      try
        call call(item.fail, [a:msg])
      catch
        call llama#msg('llama: ошибка в обработчике: ' . v:exception, 'ErrorMsg')
      endtry
    endif
  endfor
endfunction

function! s:on_start_out(ch, msg) abort
  let s:start_out .= a:msg . "\n"
  if len(s:start_out) > 8000
    let s:start_out = strpart(s:start_out, len(s:start_out) - 6000)
  endif
endfunction

function! s:on_start_exit(job, status) abort
  let s:starting = 0
  call llama#server#reset_health()
  if a:status == 0 && llama#server#health()
    call llama#msg('llama: сервер готов — ' . llama#cfg().url)
    call s:run_queue()
    return
  endif
  let tail = join(split(s:start_out, "\n")[-8:], "\n")
  call s:run_fail('сервер не запустился (' . a:status . '). ' . tail)
  call llama#msg('llama: сервер не запустился (' . a:status . '). ' . tail, 'ErrorMsg')
endfunction

function! llama#server#start_async(...) abort
  if s:starting
    call llama#msg('llama: сервер уже запускается...')
    return
  endif
  let alias = a:0 && !empty(a:1) ? a:1 : get(g:, 'llama_model', '3b')
  let s:starting = 1
  let s:start_out = ''
  call llama#msg('llama: запуск ' . alias . ' (~25–60 c, модель грузится с диска)...')
  try
    let s:job = job_start([s:ctl(), 'start', alias], {
          \ 'out_cb': function('s:on_start_out'),
          \ 'err_cb': function('s:on_start_out'),
          \ 'exit_cb': function('s:on_start_exit'),
          \ 'out_mode': 'nl',
          \ })
  catch
    let s:starting = 0
    call llama#msg('llama: не удалось выполнить ' . s:ctl() . ': ' . v:exception, 'ErrorMsg')
  endtry
endfunction

function! llama#server#ensure(Action, ...) abort
  let FailCb = a:0 ? a:1 : v:null
  if llama#server#health()
    call a:Action()
    return
  endif
  if !get(g:, 'llama_auto_server', 1)
    let msg = 'сервер не запущен. Выполните :LlamaStart'
    if type(FailCb) == v:t_func
      call call(FailCb, [msg])
    endif
    call llama#msg('llama: ' . msg, 'ErrorMsg')
    return
  endif
  call add(s:queue, {'ok': a:Action, 'fail': FailCb})
  if s:starting
    return
  endif
  call llama#server#start_async()
endfunction

function! llama#server#stop() abort
  let out = system(shellescape(s:ctl()) . ' stop 2>&1')
  call llama#server#reset_health()
  call s:run_fail('сервер остановлен пользователем')
  call llama#msg('llama: ' . trim(out))
endfunction

function! llama#server#status() abort
  let out = system(shellescape(s:ctl()) . ' status 2>&1')
  call llama#ui#show_text('llama-server', split(out, "\n"))
endfunction

function! llama#server#models() abort
  let out = system(shellescape(s:ctl()) . ' models 2>&1')
  call llama#ui#show_text('llama models', split(out, "\n"))
endfunction

function! llama#server#logs(n) abort
  let out = system(shellescape(s:ctl()) . ' logs ' . a:n . ' 2>&1')
  call llama#ui#show_text('llama-server log', split(out, "\n"))
endfunction
