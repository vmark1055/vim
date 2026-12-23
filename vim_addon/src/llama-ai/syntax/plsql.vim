" syntax/plsql.vim — Oracle PL/SQL поверх стандартного SQL.
" Достаточно для подсветки и для определения filetype в llama.vim.

if exists('b:current_syntax')
  finish
endif

runtime! syntax/sql.vim

syn case ignore
syn keyword plsqlKeyword begin end declare exception when then else elsif
      \ loop while for in out inout is as return raise pragma
      \ procedure function package body trigger cursor record type
      \ rowtype subtype constant exception_init autonomous_transaction
      \ nocopy pipelined parallel_enable result_cache deterministic
      \ bulk collect forall savepoint commit rollback
syn keyword plsqlType number varchar2 nvarchar2 char nchar clob nclob blob
      \ bfile raw long rowid urowid boolean binary_integer pls_integer
      \ simple_integer date timestamp interval
syn keyword plsqlFunc nvl nvl2 coalesce decode trunc round substr instr
      \ length upper lower trim ltrim rtrim replace regexp_like regexp_substr
      \ regexp_replace to_char to_date to_number sysdate systimestamp
      \ dbms_output put_line raise_application_error
syn keyword plsqlException no_data_found too_many_rows dup_val_on_index
      \ value_error zero_divide invalid_number others
syn keyword plsqlTodo contained TODO FIXME XXX

hi def link plsqlKeyword Keyword
hi def link plsqlType Type
hi def link plsqlFunc Function
hi def link plsqlException Exception
hi def link plsqlTodo Todo

let b:current_syntax = 'plsql'
