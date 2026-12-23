# Handoff — llama.vim

Краткое техническое резюме работы, состояние репозитория и всё необходимое для
продолжения. Все операции локальные: внешняя сеть не использовалась, root не
требуется.

Дата: 2026-12-14.

---

## 1. Что сделано

1. Изучены локальные пакеты плагина в `~/.vim/pack/llama` и пользовательские
   конфиги в `~/.config/llama-vim`.
2. Установлено фактическое состояние загрузки:
   - автоматически активны `start/llama-ai` и `start/llama-oracle`;
   - `opt/llama-ai`, `opt/llama-oracle`, `opt/llama-vim`, `opt/30-10`,
     `opt/31-10` без `:packadd` не загружаются;
   - комментарий в `~/.vimrc` про `start/llama-vim` устарел — такого каталога нет.
3. Написано руководство по командам и параметрам:
   - `docs/instruction_manual.txt` в репозитории;
   - копия `src/llama-ai/instruction_manual.txt`.
4. Создан локальный Git-репозиторий `~/MY/dev/vim_addon`:
   - исходники двух пакетов в `src/`;
   - шаблоны конфигов без секретов в `config/`;
   - скрипты `install.sh`, `uninstall.sh`, `check.sh`, `Makefile`;
   - `README.md`, `INSTALL.md` (включая раздел про Git-версии), `VERSION`,
     `CHANGELOG.md`, `.gitignore`;
   - первый коммит и аннотированный тег `v1.0.0`.
5. Скрипты проверены на изолированном `HOME` в `/tmp/opencode`:
   установка, повторная установка, `--force` с backup, `uninstall`, `check.sh`,
   защита от `--target` внутри репозитория.

---

## 2. Состояние Git-репозитория

| Параметр | Значение |
|---|---|
| Каталог | `~/MY/dev/vim_addon` |
| Ветка | `main` |
| Первый коммит | `3696dd5` — `chore: initial import llama.vim 1.0.0` |
| Тег | `v1.0.0` (аннотированный) |
| Версия в `VERSION` | `1.0.0` |
| Remote | отсутствует (по политике только локальные пути) |
| Файлов под версией | 41 в первом коммите (+ `handoff.md` отдельным коммитом) |

Проверки, которые уже проходили: `git fsck` без ошибок, `git status` чистый,
`git remote -v` пустой.

---

## 3. Карта репозитория

```
~/MY/dev/vim_addon/
├── src/
│   ├── llama-ai/            чат, explain/review/fix/refactor/doc/tests,
│   │                        автодополнение, индекс, инструменты, сервер
│   └── llama-oracle/        Oracle: SQL, схема, restore, компиляция
├── config/
│   ├── llama.vim.example    параметры Vim (webfetch/bash уже запрещены)
│   ├── config.sh.example    запуск llama-server
│   └── oracle.env.example   подключение к Oracle, без реального пароля
├── docs/instruction_manual.txt
├── install.sh               установка пакетов и конфигов
├── uninstall.sh             удаление пакетов (конфиги сохраняются)
├── check.sh                 проверка окружения и установки
├── Makefile                 make install|check|uninstall|tag
├── INSTALL.md               установка, обновление, Git-версии
├── README.md                обзор
├── VERSION / CHANGELOG.md
├── handoff.md               этот файл
└── .gitignore               исключает секреты, .gguf, логи, .llama/
```

Установка кладёт пакеты в:

- `~/.vim/pack/llama/start/llama-ai`
- `~/.vim/pack/llama/start/llama-oracle`

Конфиги (вне Git) в `~/.config/llama-vim/`:
`llama.vim`, `config.sh`, `oracle.env`, при необходимости `oracle-restore.env`.

---

## 4. Текущее состояние на этой машине

### 4.1 Пакеты

`~/.vim/pack/llama/start/llama-ai` и `start/llama-oracle` установлены и
**побайтно совпадают** с `src/` в репозитории (`diff -rq` пустой).

`~/.vim/pack/llama/opt/*` не загружаются автоматически. Не смешивать
`opt/llama-vim` с `start/*` без проверки.

### 4.2 Действующие конфиги

`~/.config/llama-vim/llama.vim` (фактические строки):

```vim
let g:llama_model = '4b'
let g:llama_lang = 'ru'
let g:llama_context_chars = 4500
let g:llama_max_tokens = 8192
let g:llama_temperature = 0.2
let g:llama_auto_server = 1
let g:llama_context_callers = 1
let g:llama_complete_enabled = 1
let g:llama_complete_tokens = 100
let g:llama_output_height = 16
let g:llama_chat_width = 92
let g:llama_project_root = '~/.vim/pack'
```

`~/.config/llama-vim/config.sh`:

```sh
LLAMA_BIN_DIR="$HOME/MY/dev/llama/llama.cpp-master/build/bin"
LLAMA_MODEL_DIR="$HOME/MY/dev/llama/model"
LLAMA_HOST=127.0.0.1
LLAMA_PORT=8080
LLAMA_THREADS=2
LLAMA_CTX=16384
LLAMA_PARALLEL=1
LLAMA_CACHE_REUSE=256
LLAMA_N_PREDICT=8192
LLAMA_START_TIMEOUT=180
LLAMA_DEFAULT_MODEL=4b
```

`~/.config/llama-vim/oracle.env`: `LLAMA_ORACLE_CONNECT` на `127.0.0.1`,
`LLAMA_ORACLE_SCHEMA=''`, `LLAMA_ORACLE_ALLOW_WRITE=1`,
`LLAMA_ORACLE_TIMEOUT=90`.

---

## 5. Незакрытые задачи (важно для продолжения)

1. **Приватность: инструменты модели.**
   В действующем `~/.config/llama-vim/llama.vim` НЕ заданы
   `g:llama_ai_allow_web` и `g:llama_ai_allow_bash`, поэтому работают дефолты
   `1` (`autoload/llama/tools.vim`). `webfetch` делает `curl -sL` на
   произвольный URL, `bash` запускает произвольную команду.
   Добавить в конец `llama.vim`:

   ```vim
   let g:llama_ai_allow_web  = 0
   let g:llama_ai_allow_bash = 0
   " при необходимости полностью: let g:llama_ai_enable_tools = 0
   ```

   Затем перезапустить Vim (флаги фиксируются при первой загрузке `tools.vim`).
   Проверка:

   ```vim
   :echo get(g:,'llama_ai_allow_web',1) get(g:,'llama_ai_allow_bash',1) get(g:,'llama_ai_enable_tools',1)
   ```

   Ожидается `0 0 1` (или `0 0 0`).

2. **Права `oracle.env`.**
   Сейчас `644`. Нужно `600`:

   ```sh
   chmod 600 ~/.config/llama-vim/oracle.env
   ```

3. **`LLAMA_ORACLE_ALLOW_WRITE=1`.**
   Разрешает DML/DDL (запись всё равно идёт только через
   `:LlamaOracleRun!` + `y`). Если запись не нужна — поставить `0`.

4. **`g:llama_project_root = '~/.vim/pack'`.**
   Это корень пакетов Vim, а не C++-проекта. Для реальной работы указать корень
   проекта или закомментировать строку (тогда работает автопоиск по `.llama`,
   `.git`, `compile_commands.json`, `CMakeLists.txt`, `Makefile`).

5. **Review-команды.**
   В `src/llama-ai` нет `autoload/llama/review.vim`, поэтому
   `:LlamaReviewFile`, `:LlamaReviewFunctions`, `:LlamaReviewBatch` и
   `<Leader>aw`, `<Leader>aU`, `<Leader>aV` дают `E117`.
   Рабочая альтернатива: `:LlamaReview` / `<Leader>av`.
   Если нужен review файла целиком — брать `autoload/llama/review.vim` из
   `opt/llama-vim` и добавлять осознанно, отдельным коммитом.

---

## 6. Изменённые / созданные файлы

### В репозитории `~/MY/dev/vim_addon`

| Файл | Статус | Назначение |
|---|---|---|
| `src/llama-ai/*` | скопированы | исходники AI-пакета |
| `src/llama-oracle/*` | скопированы | исходники Oracle-пакета |
| `src/llama-ai/instruction_manual.txt` | создан | руководство внутри пакета |
| `docs/instruction_manual.txt` | создан | то же руководство в docs |
| `config/llama.vim.example` | создан | шаблон с запретом web/bash |
| `config/config.sh.example` | создан | шаблон сервера |
| `config/oracle.env.example` | создан | шаблон Oracle без пароля |
| `install.sh` | создан | установка, backup, helptags |
| `uninstall.sh` | создан | удаление, сохранение конфигов |
| `check.sh` | создан | проверка окружения |
| `Makefile` | создан | короткие команды |
| `README.md` | создан | обзор и быстрый старт |
| `INSTALL.md` | создан | установка + Git-версии |
| `VERSION`, `CHANGELOG.md` | созданы | версия и история |
| `.gitignore` | создан | секреты, `.gguf`, логи |
| `handoff.md` | создан | этот файл |

### В системе

| Путь | Что изменено |
|---|---|
| `~/.vim/pack/llama/start/llama-ai/instruction_manual.txt` | создано руководство |
| `~/.vim/pack/llama/start/llama-ai`, `start/llama-oracle` | проверено, совпадает с `src/` |
| `~/.config/llama-vim/*` | НЕ изменялись в ходе работы |

`~/.vimrc` не менялся: устаревший комментарий про `start/llama-vim` остаётся,
на работу не влияет.

---

## 7. Как продолжать работу

### Установка / обновление / проверка

```sh
cd ~/MY/dev/vim_addon
./check.sh                      # окружение и текущая установка
./install.sh                    # первая установка
./install.sh --force            # обновление из текущего checkout
./install.sh --dry-run          # только показать действия
./uninstall.sh --yes            # удалить пакеты, конфиги сохранить
```

`install.sh` не перезаписывает существующие конфиги. При `--force` старые
пакеты уходят в `~/.vim/pack/llama/backups/<YYYYMMDD-HHMMSS>/`.

### Git-цикл

```sh
cd ~/MY/dev/vim_addon
git status -sb
git add -A
git commit -m "fix: ..."        # feat|fix|docs|refactor|chore
git log --oneline --decorate --graph --all
```

Новая версия:

```sh
# обновить VERSION и CHANGELOG.md
git commit -am "chore: release v1.1.0"
git tag -a v1.1.0 -m "llama.vim 1.1.0"
```

Установка конкретной версии:

```sh
git switch --detach v1.1.0
./install.sh --force
git switch main
```

### Локальный remote вместо облака

```sh
git init --bare ~/MY/dev/git/llama-vim.git
cd ~/MY/dev/vim_addon
git remote add origin ~/MY/dev/git/llama-vim.git
git push -u origin main
git push origin --tags
git remote -v                   # должен быть локальный путь
```

### Офлайн-перенос

```sh
cd ~/MY/dev/vim_addon
git bundle create ~/MY/dev/llama-vim.bundle --all
git bundle verify ~/MY/dev/llama-vim.bundle
```

На другой машине:

```sh
git clone ~/MY/dev/llama-vim.bundle ~/MY/dev/vim_addon
cd ~/MY/dev/vim_addon && ./install.sh
```

### Что нельзя коммитить

`oracle.env`, `oracle-restore.env`, `*.gguf`, `.llama/`, логи. `.gitignore` это
уже покрывает. Проверка:

```sh
git status --ignored
git ls-files | grep -E 'oracle\.env$|\.gguf$' || true
```

---

## 8. Быстрая проверка после любых изменений

```sh
cd ~/MY/dev/vim_addon
bash -n install.sh && bash -n uninstall.sh && bash -n check.sh
./check.sh
```

В Vim:

```vim
:LlamaSelfTest
:LlamaStatus
:LlamaLogs 80
:echo get(g:,'llama_ai_allow_web',1) get(g:,'llama_ai_allow_bash',1) get(g:,'llama_allow_remote',0)
```

## 9. Ключевые технические факты

- Плагин общается только с `127.0.0.1`/`localhost` через `curl`/`job_start`;
  `llama-server-ctl` отказывается работать с чужим `LLAMA_HOST`.
- Смена модели при живом сервере: `:LlamaRestart <alias>` (не `:LlamaStart`).
- `g:llama_max_tokens <= LLAMA_N_PREDICT`; `LLAMA_CTX` > промпт + ответ.
  Сейчас `8192 <= 8192`, `CTX=16384` — согласовано.
- Алиасы моделей: `3b`, `7b`, `1.3b`, `2b`, `4b` или путь к `.gguf`.
- Apply-команды (`:LlamaFix`, `:LlamaRefactor`, `:LlamaDoc`, `:LlamaEdit`,
  `:LlamaFixErrors`) меняют буфер; explain/review/tests/optimize/impact — только
  вывод. `:LlamaTests` не применяет результат автоматически.
- Полная справка: `:help llama` (часть примеров устарела; актуальные значения —
  в таблицах `docs/instruction_manual.txt`).
