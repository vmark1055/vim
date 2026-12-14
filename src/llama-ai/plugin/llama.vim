" plugin/llama.vim — команды, маппинги и autocmd для llama-ai.

if exists('g:loaded_llama_ai_vim')
  finish
endif
let g:loaded_llama_ai_vim = 1

if !has('job') || !has('channel')
  echohl ErrorMsg
  echomsg 'llama-ai.vim: нужен Vim с +job и +channel'
  echohl None
  finish
endif

if !exists('g:llama_ai_enable_tools')
  let g:llama_ai_enable_tools = 1
endif

let s:user_cfg = get(g:, 'llama_config_file', expand('~/.config/llama-vim/llama.vim'))
if filereadable(s:user_cfg)
  execute 'source ' . fnameescape(s:user_cfg)
endif

" ---------------------------------------------------------------- команды

command! -nargs=* LlamaAsk call llama#chat#ask_start(<f-args>)
command! LlamaChat call llama#chat#focus()
command! LlamaChatNew call llama#chat#reset()
command! LlamaChatAttach call llama#chat#attach()
command! -range LlamaExplain call llama#action('explain', <range>, <line1>, <line2>)
command! -range LlamaReview call llama#action('review', <range>, <line1>, <line2>)
command! -range LlamaImpact call llama#action('impact', <range>, <line1>, <line2>)
command! -range LlamaFix call llama#action('fix', <range>, <line1>, <line2>)
command! -range LlamaRefactor call llama#action('refactor', <range>, <line1>, <line2>)
command! -range LlamaTests call llama#action('tests', <range>, <line1>, <line2>)
command! -range LlamaDoc call llama#action('doc', <range>, <line1>, <line2>)
command! -range LlamaOptimize call llama#action('optimize', <range>, <line1>, <line2>)
command! -range -nargs=* LlamaEdit call llama#edit_cmd(<range>, <line1>, <line2>, <q-args>)
command! LlamaComplete call llama#complete#insert_now()
command! LlamaFixErrors call llama#fix_errors()
command! LlamaLastDiff call llama#last_diff()
command! LlamaSymbol call llama#symbol()
command! LlamaCallers call llama#callers()
command! LlamaIndex call llama#index()
command! LlamaContext call llama#context_preview()
command! LlamaInitProject call llama#init_project()

command! -nargs=0 LlamaReviewFile call llama#review#file()
command! -nargs=0 LlamaReviewFunctions call llama#review#functions()
command! -nargs=? LlamaReviewBatch call llama#review#batch(<q-args>)

command! -nargs=? LlamaModel call llama#model(<q-args>)
command! -nargs=? LlamaStart call llama#start(<q-args>)
command! -nargs=? LlamaRestart call llama#restart(<q-args>)
command! -nargs=0 LlamaStop call llama#stop()
command! -nargs=0 LlamaStatus call llama#server#status()
command! -nargs=0 LlamaModels call llama#server#models()
command! -nargs=? LlamaLogs call llama#server#logs(empty(<q-args>) ? 40 : str2nr(<q-args>))
command! -nargs=0 LlamaCancel call llama#cancel()
command! -nargs=0 LlamaSelfTest call llama#selftest()
command! -nargs=0 LlamaMenu call llama#menu()

" ---------------------------------------------------------------- маппинги

function! s:map_defaults() abort
  if get(g:, 'llama_no_default_mappings', 0)
    return
  endif

  nnoremap <silent> <Leader>aa :LlamaAsk<CR>
  nnoremap <silent> <Leader>ac :LlamaChat<CR>
  nnoremap <silent> <Leader>aN :LlamaChatNew<CR>
  nnoremap <silent> <Leader>aA :LlamaChatAttach<CR>

  nnoremap <silent> <Leader>ae :LlamaExplain<CR>
  xnoremap <silent> <Leader>ae :LlamaExplain<CR>
  nnoremap <silent> <Leader>av :LlamaReview<CR>
  xnoremap <silent> <Leader>av :LlamaReview<CR>
  nnoremap <silent> <Leader>af :LlamaFix<CR>
  xnoremap <silent> <Leader>af :LlamaFix<CR>
  nnoremap <silent> <Leader>aR :LlamaRefactor<CR>
  xnoremap <silent> <Leader>aR :LlamaRefactor<CR>
  nnoremap <silent> <Leader>at :LlamaTests<CR>
  xnoremap <silent> <Leader>at :LlamaTests<CR>
  nnoremap <silent> <Leader>ad :LlamaDoc<CR>
  xnoremap <silent> <Leader>ad :LlamaDoc<CR>
  nnoremap <silent> <Leader>aF :LlamaFixErrors<CR>
  nnoremap <silent> <Leader>aD :LlamaLastDiff<CR>

  nnoremap <silent> <Leader>ai :LlamaEdit<CR>
  xnoremap <silent> <Leader>ai :LlamaEdit<CR>

  nnoremap <silent> <Leader>aC :LlamaComplete<CR>
  if !hasmapto('<C-l>', 'i')
    inoremap <silent> <C-l> <C-o>:call llama#complete#trigger_or_accept()<CR>
  endif

  nnoremap <silent> <Leader>as :LlamaSymbol<CR>
  nnoremap <silent> <Leader>au :LlamaCallers<CR>
  nnoremap <silent> <Leader>aI :LlamaIndex<CR>
  nnoremap <silent> <Leader>aP :LlamaContext<CR>
  nnoremap <silent> <Leader>am :LlamaMenu<CR>
  nnoremap <silent> <Leader>aS :LlamaSelfTest<CR>
  nnoremap <silent> <Leader>aT :LlamaStatus<CR>
  nnoremap <silent> <Leader>aK :LlamaStop<CR>

  nnoremap <silent> <Leader>aw :LlamaReviewFile<CR>
  nnoremap <silent> <Leader>aU :LlamaReviewFunctions<CR>
  nnoremap <silent> <Leader>aV :LlamaReviewBatch<CR>
endfunction

call s:map_defaults()

function! s:chat_ft() abort
  setlocal nonumber norelativenumber wrap linebreak
  setlocal buflisted
  nnoremap <buffer> <silent> q :close<CR>
  nnoremap <buffer> <silent> <Leader>aa :LlamaAsk<CR>
  nnoremap <buffer> <silent> <Leader>aN :LlamaChatNew<CR>
  nnoremap <buffer> <silent> <Leader>aX :LlamaCancel<CR>
endfunction

augroup llama_vim
  autocmd!
  autocmd FileType llama-chat call s:chat_ft()
augroup END

" ---------------------------------------------------------------- autocmd

function! s:chat_ft() abort
  setlocal nonumber norelativenumber wrap linebreak
  setlocal buflisted
  nnoremap <buffer> <silent> q :close<CR>
  nnoremap <buffer> <silent> <Leader>aa :LlamaAsk<CR>
  nnoremap <buffer> <silent> <Leader>aN :LlamaChatNew<CR>
  nnoremap <buffer> <silent> <Leader>aX :LlamaCancel<CR>
endfunction

augroup llama_vim
  autocmd!
  autocmd FileType llama-chat call s:chat_ft()
augroup END

" Обновлять statusline (если пользователь добавил llama#statusline()).
" Ничего не меняем в чужом statusline автоматически.
