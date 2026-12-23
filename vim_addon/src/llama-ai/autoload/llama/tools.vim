" llama#tools#... — инструменты для llama-ai
let s:allow_web = get(g:, 'llama_ai_allow_web', 1)
let s:allow_bash = get(g:, 'llama_ai_allow_bash', 1)

function! llama#tools#enabled() abort
  return get(g:, 'llama_ai_enable_tools', 1)
endfunction

function! llama#tools#defs() abort
  if !llama#tools#enabled()
    return []
  endif
  let tools = []
  call add(tools, {'type': 'function', 'function': {'name': 'read', 'description': 'read file content', 'parameters': {'type': 'object', 'required': ['path'], 'properties': {'path': {'type': 'string'}}}}})
  call add(tools, {'type': 'function', 'function': {'name': 'write', 'description': 'write file', 'parameters': {'type': 'object', 'required': ['path', 'content'], 'properties': {'path': {'type': 'string'}, 'content': {'type': 'string'}}}}})
  call add(tools, {'type': 'function', 'function': {'name': 'delete', 'description': 'delete file', 'parameters': {'type': 'object', 'required': ['path'], 'properties': {'path': {'type': 'string'}}}}})
  call add(tools, {'type': 'function', 'function': {'name': 'edit', 'description': 'edit file', 'parameters': {'type': 'object', 'required': ['path', 'oldString', 'newString'], 'properties': {'path': {'type': 'string'}, 'oldString': {'type': 'string'}, 'newString': {'type': 'string'}, 'replaceAll': {'type': 'boolean'}}}}})
  call add(tools, {'type': 'function', 'function': {'name': 'glob', 'description': 'find files', 'parameters': {'type': 'object', 'required': ['pattern'], 'properties': {'pattern': {'type': 'string'}, 'path': {'type': 'string'}}}}})
  call add(tools, {'type': 'function', 'function': {'name': 'grep', 'description': 'search text', 'parameters': {'type': 'object', 'required': ['pattern'], 'properties': {'pattern': {'type': 'string'}, 'path': {'type': 'string'}, 'include': {'type': 'string'}}}}})
  if s:allow_bash
    call add(tools, {'type': 'function', 'function': {'name': 'bash', 'description': 'run shell', 'parameters': {'type': 'object', 'required': ['command'], 'properties': {'command': {'type': 'string'}, 'workdir': {'type': 'string'}}}}})
  endif
  if s:allow_web
    call add(tools, {'type': 'function', 'function': {'name': 'webfetch', 'description': 'fetch url', 'parameters': {'type': 'object', 'required': ['url'], 'properties': {'url': {'type': 'string'}}}}})
  endif
  return tools
endfunction

function! s:read(p) abort
  let p = expand(a:p)
  if isdirectory(p)
    let res = system('find ' . shellescape(p) . ' -maxdepth 3 -type f | head -40')
    return res
  endif
  if filereadable(p)
    let lines = readfile(p)
    return join(lines, "\n")
  endif
  return 'ERROR: not found ' . p
endfunction

function! s:write(p, content) abort
  let p = expand(a:p)
  let dir = fnamemodify(p, ':h')
  if !isdirectory(dir)
    call mkdir(dir, 'p')
  endif
  call writefile(split(a:content, "\n", 1), p)
  return 'ok'
endfunction

function! s:delete(p) abort
  let p = expand(a:p)
  if !filereadable(p) && !isdirectory(p)
    return 'ERROR: not found'
  endif
  return delete(p) == 0 ? 'ok' : 'ERROR: delete failed'
endfunction

function! s:edit(p, old, new, replaceAll) abort
  let p = expand(a:p)
  if !filereadable(p)
    return 'ERROR: not found'
  endif
  let txt = join(readfile(p), "\n")
  if a:replaceAll
    let txt2 = substitute(txt, a:old, a:new, 'g')
  else
    if stridx(txt, a:old) < 0
      return 'ERROR: not found'
    endif
    let txt2 = substitute(txt, a:old, a:new, '')
  endif
  call writefile(split(txt2, "\n", 1), p)
  return 'ok'
endfunction

function! s:glob(pattern, path) abort
  let dir = empty(a:path) ? getcwd() : expand(a:path)
  let pat = a:pattern
  if stridx(pat, '/') != 0 && stridx(pat, '~') != 0
    let pat = dir . '/' . pat
  endif
  let res = glob(pat, 0, 1)
  return join(res, "\n")
endfunction

function! s:grep(pattern, path, include) abort
  let dir = empty(a:path) ? getcwd() : expand(a:path)
  if executable('rg')
    let cmd = 'rg -n --no-heading ' . shellescape(a:pattern) . ' ' . shellescape(dir)
    if !empty(a:include)
      let cmd .= ' -g ' . shellescape(a:include)
    endif
    let out = system(cmd)
    return out
  endif
  let files = glob(dir . '/**/*', 0, 1)
  let res = []
  for f in files
    if !filereadable(f) | continue | endif
    if !empty(a:include) && f !~# a:include | continue | endif
    let lines = readfile(f)
    let i = 0
    for l in lines
      if l =~# a:pattern
        call add(res, f . ':' . (i+1) . ':' . l)
      endif
      let i += 1
    endfor
  endfor
  return join(res, "\n")
endfunction

function! s:bash(cmd, workdir) abort
  if !s:allow_bash
    return 'ERROR: disabled'
  endif
  let dir = empty(a:workdir) ? getcwd() : expand(a:workdir)
  let old = getcwd()
  try
    exe 'cd ' . fnameescape(dir)
    " Завершающий перевод строки обязателен: Vim добавляет перенаправление
    " вывода к команде. Без него heredoc, заканчивающийся на "EOF",
    " ломается, и system() падает с E282.
    let out = system(a:cmd . "\n")
  finally
    exe 'cd ' . fnameescape(old)
  endtry
  return out
endfunction

function! s:webfetch(url, fmt) abort
  if !s:allow_web
    return 'ERROR: disabled'
  endif
  let out = system('curl -sL --max-time 30 ' . shellescape(a:url))
  return out
endfunction

function! llama#tools#call(name, args) abort
  let args = type(a:args) == v:t_dict ? a:args : {}
  if a:name ==# 'read'
    return s:read(get(args, 'path', get(args, 'file', get(args, 'file_path', ''))))
  elseif a:name ==# 'write'
    return s:write(get(args, 'path', ''), get(args, 'content', ''))
  elseif a:name ==# 'delete'
    return s:delete(get(args, 'path', ''))
  elseif a:name ==# 'edit'
    return s:edit(get(args, 'path', ''), get(args, 'oldString', get(args, 'old', '')), get(args, 'newString', get(args, 'new', '')), get(args, 'replaceAll', 0))
  elseif a:name ==# 'glob'
    return s:glob(get(args, 'pattern', ''), get(args, 'path', ''))
  elseif a:name ==# 'grep'
    return s:grep(get(args, 'pattern', get(args, 'query', '')), get(args, 'path', ''), get(args, 'include', ''))
  elseif a:name ==# 'bash'
    return s:bash(get(args, 'command', get(args, 'cmd', '')), get(args, 'workdir', ''))
  elseif a:name ==# 'webfetch'
    return s:webfetch(get(args, 'url', ''))
  endif
  return 'ERROR: unknown'
endfunction
