" ftdetect/llama.vim — Oracle PL/SQL файлы (пакеты, процедуры, триггеры, типы).
augroup llama_ftdetect
  autocmd!
  " setlocal, а не setfiletype: Vim по умолчанию уже ставит *.pkb → sql,
  " а нам нужен plsql (см. syntax/plsql.vim и контекст Oracle).
  autocmd BufRead,BufNewFile *.pkb,*.pks,*.pls,*.prc,*.fnc,*.trg,*.typ,*.tyb
        \ setlocal filetype=plsql
augroup END
