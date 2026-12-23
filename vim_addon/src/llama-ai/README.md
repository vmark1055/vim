# llama.vim — локальный llama.cpp в Vim

Плагин для Vim, который даёт чат, объяснение кода, review, правки и Oracle SQL
через **локальный** `llama-server` из [llama.cpp](https://github.com/ggml-org/llama.cpp).
Никаких облачных API, телеметрии и передачи кода в сеть.

Работает без `+terminal` и без `+python3`: HTTP идёт через `curl` + `job_start`,
потоковый SSE разбирается на Vimscript.

## Что умеет

- чат с историей в отдельном сплите;
- объяснение функции/выделения, code review, оценка влияния;
- fix / refactor / doc / tests с применением в буфер и отменой через `u`;
- автодополнение кода в insert mode (`<C-l>`);
- контекст большого C++ проекта без embeddings: ctags, grep, `#include`-граф,
  `.llama/project.md`;
- Oracle: вопрос → SQL, выполнение read-only, `EXPLAIN PLAN`, `DESC`,
  кэш схемы;
- отдельная схема в FREEPDB1 для восстановления прикладных скриптов;
- инвентаризация SQL-скриптов проекта: классы, дубли, риски, `@` и `&&`;
- выполнение плана в отдельной схеме с подстановкой `&&`-переменных,
  перенаправлением `DBO.`/`USAGE.`, логом и компиляцией невалидных объектов;
- review файла и пакетный review функций из ctags.

## Требования

- Vim 8.2+ с `+job`, `+channel`, `+popupwin`;
- собранный `llama-server` и модели `.gguf`;
- `curl`, Universal Ctags, `grep`, `timeout`;
- для Oracle: `sqlplus` и локальный Oracle (например, Docker `oracle-free`);
- GPU не требуется.

## Установка

Плагин ожидается в `~/.vim/pack/llama/start/llama-vim`:

```sh
chmod +x ~/.vim/pack/llama/start/llama-vim/bin/llama-server-ctl
chmod +x ~/.vim/pack/llama/start/llama-vim/bin/llama-index.sh
vim -c 'helptags ~/.vim/pack/llama/start/llama-vim/doc' -c q
```

Проверка:

```vim
:LlamaSelfTest
```

## Настройка

Сервер и модель — `~/.config/llama-vim/config.sh`:

```sh
LLAMA_BIN_DIR="$HOME/MY/dev/llama/llama.cpp-master/build/bin"
LLAMA_MODEL_DIR="$HOME/MY/dev/llama/model"
LLAMA_HOST=127.0.0.1
LLAMA_PORT=8080
LLAMA_THREADS=3
LLAMA_CTX=4096
LLAMA_PARALLEL=1
LLAMA_DEFAULT_MODEL=3b
```

Параметры плагина — `~/.config/llama-vim/llama.vim`:

```vim
let g:llama_model = '3b'
let g:llama_context_chars = 9000
let g:llama_max_tokens = 700
let g:llama_auto_server = 1
" Для Qwen3/3.5: 0 — не тратить ответ на reasoning.
let g:llama_enable_thinking = 0
```

Oracle — `~/.config/llama-vim/oracle.env`:

```sh
LLAMA_ORACLE_CONNECT='system/пароль@//127.0.0.1:1521/FREEPDB1'
LLAMA_ORACLE_SCHEMA=''
LLAMA_ORACLE_ALLOW_WRITE=0
LLAMA_ORACLE_TIMEOUT=90
```

Отдельная схема для восстановления:

```vim
let g:llama_oracle_restore_user = 'LLAMA_RESTORE'
let g:llama_oracle_restore_tablespace = 'USERS'
" пусто — плагин спросит пароль или сгенерирует его
let g:llama_oracle_restore_password = ''
" выполнение: по умолчанию опасные операторы пропускаются
let g:llama_oracle_restore_risky = 0
" значения &&-переменных; TS_* по умолчанию = tablespace схемы
let g:llama_oracle_restore_defines = {}
" DBO./USAGE. по умолчанию перенаправляются в restore-схему
let g:llama_oracle_restore_schema_map = {}
let g:llama_oracle_restore_timeout = 120
```

Создание (пароль сохраняется в `~/.config/llama-vim/oracle-restore.env`,
chmod 600), инвентаризация и план:

```vim
:LlamaOracleSchemaCreate! DBO
:LlamaOracleSchemaStatus
:LlamaOracleScripts
:LlamaOracleRestore
```

Выполнение (после подтверждения) и проверка невалидных объектов:

```vim
:LlamaOracleRestore!
:LlamaOracleCompile!
```

Отчёт и лог: `.llama/oracle/restore.md`, `.llama/oracle/restore.log`.
Файлы с `DROP`/`TRUNCATE`/`DELETE` по умолчанию пропускаются; для них
нужно `let g:llama_oracle_restore_risky = 1` и ввод `yes`.

## Быстрый старт

```vim
:LlamaStart 3b
:LlamaIndex          " один раз для проекта
:LlamaInitProject    " заполнить .llama/project.md
```

Дальше в C++ файле:

| Клавиши | Действие |
|---|---|
| `<Leader>ae` | объяснить функцию |
| `<Leader>av` | code review |
| `<Leader>af` | исправить и применить |
| `<Leader>ai` | изменить по инструкции |
| `<Leader>ac` | чат |
| `<C-l>` (insert) | сгенерировать/принять дополнение |
| `<Leader>aI` | построить индекс |
| `<Leader>aw` | review файла целиком |
| `<Leader>aU` | список функций файла |
| `<Leader>aV` | review функций пакетом |
| `<Leader>oq` | Oracle: вопрос → SQL |
| `<Leader>or` | Oracle: выполнить read-only |
| `<Leader>oe` | Oracle: explain plan |
| `<Leader>oN` | Oracle: план создания схемы |
| `<Leader>oW` | Oracle: создать схему |
| `<Leader>oI` | Oracle: состояние схемы |
| `<Leader>oL` | Oracle: список схем |
| `<Leader>oF` | Oracle: инвентаризация SQL |
| `<Leader>oX` | Oracle: план восстановления |
| `<Leader>oE` | Oracle: выполнить восстановление |
| `<Leader>oC` | Oracle: компиляция невалидных объектов |

Полный список — `:help llama`.

## Приватность

- разрешены только `127.0.0.1`, `localhost`, `[::1]`;
- `llama-server-ctl` отказывается работать с внешним HOST;
- запросы, файлы и фрагменты кода не покидают машину;
- Oracle-пароль передаётся `sqlplus` через stdin, не в аргументах процесса.

## Скорость

На ноутбуке без GPU (i5-4200M, 4 потока, 11 ГБ RAM):

- 3B Q4_K_M: ~12.5 t/s prefill, ~3.3–4.9 t/s генерация — рабочий вариант;
- 7B Q4_K_M: ~4.1 t/s prefill, ~2.2 t/s генерация — медленно;
- 1.3B Q4_K_M: ~11 t/s генерация — быстро, но слабее.

## Структура

```
plugin/llama.vim          команды, маппинги, autocmd
autoload/llama.vim        конфиг, действия, apply, индекс, меню, self-test
autoload/llama/http.vim   потоковый SSE-клиент (curl + job_start)
autoload/llama/server.vim запуск и health llama-server
autoload/llama/context.vim сбор контекста проекта
autoload/llama/review.vim review файла и функций
autoload/llama/chat.vim   чат
autoload/llama/complete.vim автодополнение
autoload/llama/oracle.vim Oracle через sqlplus
autoload/llama/ui.vim     буферы, панели, попапы
bin/llama-server-ctl      управление сервером
bin/llama-index.sh        ctags-индекс проекта
doc/llama.txt             справка :help llama
```

## Лицензия

Используйте свободно в своих проектах.
