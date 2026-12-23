" llama#http#... — клиент llama-server (OpenAI-совместимый API), non-stream
let s:reqs = {}
let s:next_id = 0

function! s:json_sync(r, payload) abort
  try
    let j = json_decode(a:payload)
  catch
    let a:r.error = 'bad json'
    return
  endtry
  if type(j) != v:t_dict
    let a:r.error = 'bad response'
    return
  endif
  if has_key(j, 'error')
    let e = j.error
    let a:r.error = type(e) == v:t_dict ? get(e, 'message', string(e)) : string(e)
    return
  endif
  if has_key(j, 'usage') && type(j.usage) == v:t_dict
    let a:r.usage = j.usage
  endif
  let choices = get(j, 'choices', [])
  if empty(choices) || type(choices[0]) != v:t_dict
    let a:r.error = 'empty choices'
    return
  endif
  let c = choices[0]
  let m = get(c, 'message', {})
  if type(m) == v:t_dict
    if has_key(m, 'content') && type(m.content) == v:t_string
      let a:r.text = m.content
    endif
    if has_key(m, 'tool_calls')
      let a:r.tool_calls = m.tool_calls
    endif
    if has_key(m, 'reasoning_content') && type(m.reasoning_content) == v:t_string
      let a:r.reasoning = m.reasoning_content
    endif
  endif
  if empty(get(a:r, 'text', '')) && has_key(c, 'text') && type(c.text) == v:t_string
    let a:r.text = c.text
  endif
endfunction

function! s:finish(r, err, code) abort
  if !has_key(s:reqs, a:r.id)
    return
  endif
  if a:code == 0 && empty(a:err)
    if type(a:r.on_done) == v:t_func
      try
        let args = [get(a:r, 'text', ''), get(a:r, 'usage', {})]
        " Третий аргумент передаём только при наличии tool_calls: обработчики
        " без varargs (действия, автодополнение) не должны падать с E118.
        let calls = get(a:r, 'tool_calls', [])
        if !empty(calls)
          call add(args, calls)
        endif
        call call(a:r.on_done, args)
      catch
        call llama#err('llama: on_done: ' . v:exception)
      endtry
    endif
  else
    if type(a:r.on_error) == v:t_func
      try
        call call(a:r.on_error, [empty(a:err) ? 'ошибка' : a:err])
      catch
        call llama#err('llama: on_error: ' . v:exception)
      endtry
    endif
  endif
  call remove(s:reqs, a:r.id)
endfunction

function! s:out_sync(id, ch, data) abort
  let r = get(s:reqs, a:id, {})
  if empty(r)
    return
  endif
  let r.out = get(r, 'out', '') . a:data
endfunction

function! s:err_sync(id, ch, msg) abort
  let r = get(s:reqs, a:id, {})
  if empty(r)
    return
  endif
  let r.stderr = get(r, 'stderr', '') . a:msg
endfunction

function! s:exit_sync(id, job, status) abort
  let r = get(s:reqs, a:id, {})
  if empty(r)
    return
  endif
  if a:status != 0
    call s:finish(r, empty(get(r, 'stderr', '')) ? 'curl завершился с кодом ' . a:status : trim(r.stderr), 2)
    return
  endif
  call s:json_sync(r, get(r, 'out', ''))
  if !empty(get(r, 'error', ''))
    call s:finish(r, r.error, 2)
    return
  endif
  " Ответ без текста допустим, если модель запросила инструменты: текст
  " появится после их выполнения. Ошибкой считаем только полностью пустой ответ.
  if empty(get(r, 'text', '')) && empty(get(r, 'tool_calls', []))
    if !empty(get(r, 'reasoning', ''))
      call s:finish(r, 'модель вернула только reasoning', 2)
    else
      call s:finish(r, 'пустой ответ сервера', 2)
    endif
    return
  endif
  call s:finish(r, '', 0)
endfunction

function! llama#http#chat(messages, opts) abort
  let cfg = llama#cfg()
  let opts = a:opts
  let id = s:next_id + 1
  let s:next_id = id

  let payload = {
        \ 'model': get(opts, 'model', cfg.model),
        \ 'messages': a:messages,
        \ 'temperature': get(opts, 'temperature', 0.0),
        \ 'max_tokens': get(opts, 'max_tokens', 1024),
        \ 'stream': v:false,
        \ 'cache_prompt': v:true,
        \ 'chat_template_kwargs': {
        \   'enable_thinking': get(g:, 'llama_enable_thinking', 0) ? v:true : v:false,
        \ },
        \ }
  if has_key(opts, 'tools') && !empty(opts.tools)
    let payload.tools = opts.tools
  endif
  if has_key(opts, 'stop')
    let payload.stop = opts.stop
  endif
  if has_key(opts, 'top_p')
    let payload.top_p = opts.top_p
  endif

  let r = {'id': id, 'out': '', 'text': '', 'reasoning': '', 'usage': {}, 'tool_calls': [],
        \ 'error': '', 'stderr': '', 'job': v:null, 'canceled': 0,
        \ 'on_done': get(opts, 'on_done', v:null),
        \ 'on_error': get(opts, 'on_error', v:null)}
  let s:reqs[id] = r

  let args = ['curl', '-sS', '--max-time', string(cfg.timeout),
        \ '-H', 'Content-Type: application/json',
        \ '--data-binary', json_encode(payload),
        \ cfg.url . '/v1/chat/completions']
  try
    let r.job = job_start(args, {
          \ 'out_mode': 'raw',
          \ 'out_cb': function('s:out_sync', [id]),
          \ 'err_cb': function('s:err_sync', [id]),
          \ 'exit_cb': function('s:exit_sync', [id]),
          \ 'stoponexit': 'term',
          \ })
    if job_status(r.job) ==# 'fail'
      throw 'job_start fail'
    endif
  catch
    call remove(s:reqs, id)
    let msg = 'llama: не удалось запустить curl: ' . v:exception
    call llama#err(msg)
    if type(r.on_error) == v:t_func
      call call(r.on_error, [msg])
    endif
    return 0
  endtry
  return id
endfunction

function! llama#http#models() abort
  let cfg = llama#cfg()
  let out = system('curl -sf --max-time 3 ' . shellescape(cfg.url . '/v1/models') . ' 2>/dev/null')
  if v:shell_error != 0 || empty(out)
    return []
  endif
  try
    let j = json_decode(out)
  catch
    return []
  endtry
  return map(get(j, 'data', []), 'v:val.id')
endfunction

function! llama#http#cancel(id) abort
  let r = get(s:reqs, a:id, {})
  if empty(r)
    return
  endif
  let r.canceled = 1
  if type(r.job) == v:t_job && job_status(r.job) ==# 'run'
    call job_stop(r.job, 'term')
  endif
endfunction

function! llama#http#cancel_all() abort
  for id in keys(s:reqs)
    call llama#http#cancel(str2nr(id))
  endfor
endfunction

function! llama#http#busy() abort
  return !empty(s:reqs)
endfunction

function! llama#http#active() abort
  return len(s:reqs)
endfunction
