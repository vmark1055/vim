" plugin/llama.vim — команды, маппинги и autocmd для llama.vim.
" Требуется Vim с +job и +channel (без +terminal и +python3 тоже работает).

if exists('g:loaded_llama_oracle_vim')
  finish
endif
let g:loaded_llama_oracle_vim = 1

if !has('job') || !has('channel')
  echohl ErrorMsg
  echomsg 'llama-oracle.vim: нужен Vim с +job и +channel'
  echohl None
  finish
endif

let s:user_cfg = get(g:, 'llama_oracle_config_file', get(g:, 'llama_config_file', expand('~/.config/llama-vim/oracle.vim')))
if filereadable(s:user_cfg)
  execute 'source ' . fnameescape(s:user_cfg)
endif

" ---------------------------------------------------------------- команды

command! -nargs=* LlamaOracleAsk call llama#oracle#ask_start(<f-args>)
command! -nargs=? -bang LlamaOracleSchema call llama#oracle#schema_cmd(<q-args>, <bang>0)
command! -range -bang LlamaOracleRun call llama#oracle#run(<line1>, <line2>, <bang>0)
command! -range LlamaOracleExplain call llama#oracle#explain(<line1>, <line2>)
command! -nargs=1 LlamaOracleDescribe call llama#oracle#describe(<q-args>)
command! -nargs=0 LlamaOracleCommit call llama#oracle#commit()
command! -nargs=0 LlamaOracleRollback call llama#oracle#rollback()
command! -nargs=0 LlamaOracleTest call llama#oracle#show_test()

command! -nargs=? -bang LlamaOracleSchemaCreate call llama#oracle#schema_create(<q-args>, <bang>0)
command! -nargs=? -bang LlamaOracleSchemaDrop call llama#oracle#schema_drop(<q-args>, <bang>0)
command! -nargs=0 LlamaOracleSchemaStatus call llama#oracle#schema_status()
command! -nargs=0 LlamaOracleSchemaList call llama#oracle#schema_list()
command! -nargs=? LlamaOracleScripts call llama#oracle#scripts(<q-args>)
command! -nargs=? -bang LlamaOracleRestore call llama#oracle#restore(<q-args>, <bang>0)
command! -nargs=? -bang LlamaOracleCompile call llama#oracle#compile(<q-args>, <bang>0)

" ---------------------------------------------------------------- маппинги

function! s:map_defaults() abort
  if get(g:, 'llama_oracle_no_default_mappings', get(g:, 'llama_no_default_mappings', 0))
    return
  endif

  nnoremap <silent> <Leader>oq :LlamaOracleAsk<CR>
  nnoremap <silent> <Leader>os :LlamaOracleSchema<CR>
  nnoremap <silent> <Leader>oS :LlamaOracleSchema!<CR>
  nnoremap <silent> <Leader>or :LlamaOracleRun<CR>
  xnoremap <silent> <Leader>or :LlamaOracleRun<CR>
  nnoremap <silent> <Leader>oR :LlamaOracleRun!<CR>
  xnoremap <silent> <Leader>oR :LlamaOracleRun!<CR>
  nnoremap <silent> <Leader>oe :LlamaOracleExplain<CR>
  xnoremap <silent> <Leader>oe :LlamaOracleExplain<CR>
  nnoremap <silent> <Leader>od :LlamaOracleDescribe <C-r><C-w><CR>
  nnoremap <silent> <Leader>oc :LlamaOracleCommit<CR>
  nnoremap <silent> <Leader>ob :LlamaOracleRollback<CR>
  nnoremap <silent> <Leader>oT :LlamaOracleTest<CR>
  nnoremap <silent> <Leader>oN :LlamaOracleSchemaCreate<CR>
  nnoremap <silent> <Leader>oW :LlamaOracleSchemaCreate!<CR>
  nnoremap <silent> <Leader>oI :LlamaOracleSchemaStatus<CR>
  nnoremap <silent> <Leader>oL :LlamaOracleSchemaList<CR>
  nnoremap <silent> <Leader>oF :LlamaOracleScripts<CR>
  nnoremap <silent> <Leader>oX :LlamaOracleRestore<CR>
  nnoremap <silent> <Leader>oE :LlamaOracleRestore!<CR>
  nnoremap <silent> <Leader>oC :LlamaOracleCompile<CR>
endfunction

call s:map_defaults()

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
