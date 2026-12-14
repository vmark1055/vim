# Установка и развёртывание llama.vim

Руководство для репозитория `~/MY/dev/vim_addon`. Все команды выполняются
от обычного пользователя. **Root не нужен.** Внешняя сеть не используется.

---

## 1. Состав репозитория

```
vim_addon/
├── src/
│   ├── llama-ai/              исходники чата, действий, автодополнения, инструментов
│   └── llama-oracle/          исходники Oracle-команд
├── config/
│   ├── llama.vim.example      шаблон параметров Vim-плагина
│   ├── config.sh.example      шаблон запуска llama-server
│   └── oracle.env.example     шаблон подключения к Oracle (без секрета)
├── docs/
│   └── instruction_manual.txt руководство по командам и параметрам
├── install.sh                 установка
├── uninstall.sh               удаление
├── check.sh                   проверка окружения и установки
├── Makefile                   make install/check/uninstall/tag
├── VERSION                    текущая версия
├── CHANGELOG.md               история версий
└── INSTALL.md                 этот файл
```

Плагин ставится двумя пакетами Vim:

- `~/.vim/pack/llama/start/llama-ai`
- `~/.vim/pack/llama/start/llama-oracle`

Конфиги не входят в Git и лежат отдельно:

- `~/.config/llama-vim/llama.vim`
- `~/.config/llama-vim/config.sh`
- `~/.config/llama-vim/oracle.env`
- `~/.config/llama-vim/oracle-restore.env` (создаётся при необходимости)

---

## 2. Требования

| Компонент | Проверка |
|---|---|
| Vim 8.2+ с `+job`, `+channel`, `+popupwin` | `vim --version` |
| `curl` | `command -v curl` |
| Universal Ctags | `command -v ctags` |
| `grep`, `timeout` | `command -v grep timeout` |
| `llama-server`, `llama-cli`, модели `.gguf` | локальная сборка llama.cpp |
| `sqlplus` | только для Oracle |
| `git` | для версионирования |

Python, `+terminal` и GPU не требуются.

---

## 3. Быстрая установка

```sh
cd ~/MY/dev/vim_addon
./install.sh
```

Скрипт:

1. Проверяет исходники и шаблоны.
2. Создаёт `~/.vim/pack/llama/start`.
3. Копирует `src/llama-ai` и `src/llama-oracle`.
4. Выставляет `755` на `bin/llama-server-ctl` и `bin/llama-index.sh`.
5. Перестраивает `helptags` (Vim запускается с `-Nu NONE`).
6. Создаёт конфиги из шаблонов **только если их ещё нет**.
7. Существующие конфиги не перезаписывает.

Опции:

| Опция | Смысл |
|---|---|
| `--target DIR` | другой каталог установки, только абсолютный путь |
| `--config-dir DIR` | другой каталог конфигов |
| `--force` | заменить установленные пакеты, сделав backup |
| `--no-config` | не создавать конфиги |
| `--dry-run` | показать действия без изменений |

При `--force` старые каталоги перемещаются в:

```
~/.vim/pack/llama/backups/<YYYYMMDD-HHMMSS>/
```

Ничего не удаляется безвозвратно.

### Проверка после установки

```sh
cd ~/MY/dev/vim_addon
./check.sh
```

Затем в Vim:

```vim
:LlamaSelfTest
:LlamaStatus
```

---

## 4. Ручная установка

Если не хотите запускать скрипт:

```sh
mkdir -p ~/.vim/pack/llama/start
cp -a ~/MY/dev/vim_addon/src/llama-ai ~/.vim/pack/llama/start/
cp -a ~/MY/dev/vim_addon/src/llama-oracle ~/.vim/pack/llama/start/
chmod 755 ~/.vim/pack/llama/start/llama-ai/bin/llama-server-ctl
chmod 755 ~/.vim/pack/llama/start/llama-ai/bin/llama-index.sh
chmod 755 ~/.vim/pack/llama/start/llama-oracle/bin/llama-server-ctl
chmod 755 ~/.vim/pack/llama/start/llama-oracle/bin/llama-index.sh

( cd ~/.vim/pack/llama/start/llama-ai/doc && vim -Nu NONE -es -c 'helptags .' -c q )
( cd ~/.vim/pack/llama/start/llama-oracle/doc && vim -Nu NONE -es -c 'helptags .' -c q )
```

Конфиги:

```sh
mkdir -p ~/.config/llama-vim
cp ~/MY/dev/vim_addon/config/llama.vim.example  ~/.config/llama-vim/llama.vim
cp ~/MY/dev/vim_addon/config/config.sh.example  ~/.config/llama-vim/config.sh
cp ~/MY/dev/vim_addon/config/oracle.env.example ~/.config/llama-vim/oracle.env
chmod 600 ~/.config/llama-vim/oracle.env
```

---

## 5. Настройка

### 5.1 Параметры плагина

Файл: `~/.config/llama-vim/llama.vim`

Минимум, который нужно проверить:

```vim
let g:llama_model = '4b'
let g:llama_lang = 'ru'
let g:llama_context_chars = 4500
let g:llama_max_tokens = 8192
let g:llama_temperature = 0.2
let g:llama_auto_server = 1
let g:llama_complete_enabled = 1

" Приватность: запрет выхода в интернет через инструменты модели
let g:llama_ai_allow_web  = 0
let g:llama_ai_allow_bash = 0
```

Если инструменты модели не нужны вообще:

```vim
let g:llama_ai_enable_tools = 0
```

Тогда чат не сможет сам читать/писать файлы, но команды explain/review/fix и
остальные продолжат работать.

Корень проекта:

```vim
" Пусто — автопоиск по .llama, .git, compile_commands.json, CMakeLists.txt, Makefile.
" Для большого C++ проекта лучше указать явно.
let g:llama_project_root = '/path/to/project'
```

### 5.2 Параметры сервера

Файл: `~/.config/llama-vim/config.sh`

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

Правила:

- `LLAMA_HOST` — только `127.0.0.1`, `localhost` или `::1`;
- `g:llama_max_tokens <= LLAMA_N_PREDICT`;
- `LLAMA_CTX` больше, чем промпт плюс ответ;
- после правки: `:LlamaRestart`.

### 5.3 Oracle

Файл: `~/.config/llama-vim/oracle.env`

```sh
LLAMA_ORACLE_CONNECT='system/CHANGE_ME@//127.0.0.1:1521/FREEPDB1'
LLAMA_ORACLE_SCHEMA=''
LLAMA_ORACLE_ALLOW_WRITE=0
LLAMA_ORACLE_TIMEOUT=90
```

Обязательно:

```sh
chmod 600 ~/.config/llama-vim/oracle.env
```

`LLAMA_ORACLE_ALLOW_WRITE=1` разрешает DML/DDL. Включайте только при
необходимости; запись всё равно требует `:LlamaOracleRun!` и подтверждения `y`.

### 5.4 Применение

```vim
:LlamaRestart 4b
:LlamaStatus
```

---

## 6. Проверка

```sh
cd ~/MY/dev/vim_addon
./check.sh
```

Скрипт проверяет:

- `+job`, `+channel`, `+popupwin`;
- `curl`, `ctags`, `grep`, `timeout`, `sqlplus`;
- наличие файлов плагина и права на `bin/*`;
- конфиги и права `oracle.env`;
- что `g:llama_ai_allow_web=0` и `g:llama_ai_allow_bash=0`;
- что `LLAMA_HOST` — localhost;
- health сервера на `127.0.0.1:8080`.

В Vim:

```vim
:LlamaSelfTest
:LlamaStatus
:LlamaModels
```

---

## 7. Обновление

### Из локального Git-репозитория

Если настроен локальный remote (раздел 10.8):

```sh
cd ~/MY/dev/vim_addon
git status -sb
git fetch --tags
git switch main
git pull --ff-only
./install.sh --force
```

Если remote нет, обновление — это переключение на нужный тег или коммит:

```sh
cd ~/MY/dev/vim_addon
git switch --detach v1.1.0
./install.sh --force
git switch main
```

После обновления перезапустите Vim. Существующие конфиги сохраняются.

### Без Git

Скопируйте новый каталог `vim_addon` с носителя и выполните:

```sh
cd /path/to/new/vim_addon
./install.sh --force
```

Старые пакеты будут сохранены в `~/.vim/pack/llama/backups/`.

---

## 8. Удаление

```sh
cd ~/MY/dev/vim_addon
./uninstall.sh
```

Удаляются только:

- `~/.vim/pack/llama/start/llama-ai`
- `~/.vim/pack/llama/start/llama-oracle`

Конфиги сохраняются. Полное удаление конфигов:

```sh
./uninstall.sh --purge-config
```

Без вопросов:

```sh
./uninstall.sh --yes
```

---

## 9. Перенос на другую машину без сети

### Вариант 1: git bundle

В исходном репозитории:

```sh
cd ~/MY/dev/vim_addon
git bundle create ~/MY/dev/llama-vim.bundle --all
git bundle verify ~/MY/dev/llama-vim.bundle
```

Перенесите `llama-vim.bundle` на другую машину через USB/локальный носитель
и выполните:

```sh
git clone ~/MY/dev/llama-vim.bundle ~/MY/dev/vim_addon
cd ~/MY/dev/vim_addon
git tag -l
git switch main
./install.sh
```

### Вариант 2: обычный архив

```sh
cd ~/MY/dev
tar czf llama-vim-src.tar.gz vim_addon
```

На другой машине:

```sh
tar xzf llama-vim-src.tar.gz
cd vim_addon
./install.sh
```

Git-история в архив не попадёт. Для полного переноса используйте bundle.

---

## 10. Работа с версиями Git

Раздел относится только к репозиторию `~/MY/dev/vim_addon`. Все операции
локальные; внешние remote не используются.

### 10.1 Модель версий

- `main` — стабильная ветка.
- Теги — аннотированные, формат `vMAJOR.MINOR.PATCH`, например `v1.0.0`.
- `MAJOR` — несовместимые изменения команд/конфигов.
- `MINOR` — новые возможности без поломки совместимости.
- `PATCH` — исправления.
- Файл `VERSION` содержит версию без префикса `v`.

Текущая версия: `1.0.0`, тег `v1.0.0`.

### 10.2 Первый коммит и тег

Если репозиторий создаётся заново:

```sh
cd ~/MY/dev/vim_addon
git init -b main
git config user.name "vmark"
git config user.email "vmark@localhost"

git add .
git commit -m "chore: initial import llama.vim"
git tag -a v1.0.0 -m "llama.vim 1.0.0"
```

Проверка:

```sh
git status -sb
git log --oneline --decorate --graph --all
git tag -n
```

`git config` без `--global` меняет только этот репозиторий.

### 10.3 Ежедневный цикл

```sh
cd ~/MY/dev/vim_addon
git status -sb
git diff
git add -A
git commit -m "fix: ..."
```

Примеры сообщений:

- `feat: add ...`
- `fix: correct ...`
- `docs: update ...`
- `refactor: ...`
- `chore: ...`

Перед коммитом проверяйте, что в индекс не попали секреты:

```sh
git status --ignored
git diff --cached
```

### 10.4 Ветки

```sh
git switch -c feature/my-change
# правки
git add -A
git commit -m "feat: my change"

git switch main
git merge --no-ff feature/my-change
git branch -d feature/my-change
```

Для экспериментов с версией:

```sh
git worktree add ../vim_addon-test v1.0.0
cd ../vim_addon-test
./install.sh --force
```

После проверки:

```sh
cd ~/MY/dev/vim_addon
git worktree remove ../vim_addon-test
```

### 10.5 Просмотр истории и различий

```sh
git log --oneline --decorate --graph --all
git show v1.0.0
git show v1.0.0:VERSION
git diff v1.0.0..HEAD -- src
git diff --stat
git describe --tags --always
```

### 10.6 Установка конкретной версии

Из существующего репозитория:

```sh
cd ~/MY/dev/vim_addon
git switch --detach v1.0.0
./install.sh --force
# проверка в Vim
git switch main
```

Или во временный каталог:

```sh
git clone ~/MY/dev/vim_addon /tmp/llama-vim-v1.0.0
cd /tmp/llama-vim-v1.0.0
git checkout v1.0.0
./install.sh --force
```

### 10.7 Откат

Безопасный откат изменения в исходниках:

```sh
git revert <commit>
```

Откат к тегу с удалением локальных правок:

```sh
git reset --hard v1.0.0
```

`git reset --hard` уничтожает незакоммиченные изменения. Применяйте только
если уверены. Для отката уже установленного плагина достаточно установить
предыдущий тег через `./install.sh --force`.

### 10.8 Локальный bare-репозиторий вместо GitHub

Внешний remote не нужен. Создайте локальный bare-репозиторий:

```sh
git init --bare ~/MY/dev/git/llama-vim.git

cd ~/MY/dev/vim_addon
git remote add origin ~/MY/dev/git/llama-vim.git
git push -u origin main
git push origin --tags
```

Проверка, что remote локальный:

```sh
git remote -v
```

Должен быть путь `~/MY/dev/git/llama-vim.git`, а не `https://...`.

Клонирование:

```sh
git clone ~/MY/dev/git/llama-vim.git ~/MY/dev/vim_addon-clone
```

### 10.9 Git bundle для офлайн-передачи

```sh
cd ~/MY/dev/vim_addon
git bundle create ~/MY/dev/llama-vim.bundle --all
git bundle verify ~/MY/dev/llama-vim.bundle
git bundle list-heads ~/MY/dev/llama-vim.bundle
```

Восстановление:

```sh
git clone ~/MY/dev/llama-vim.bundle ~/MY/dev/vim_addon-restore
cd ~/MY/dev/vim_addon-restore
git tag -l
git switch main
```

Bundle можно хранить на локальном носителе как резервную копию истории.

### 10.10 Секреты и Git

Никогда не коммитьте:

- `~/.config/llama-vim/oracle.env`;
- `~/.config/llama-vim/oracle-restore.env`;
- `*.gguf`;
- логи, `.llama/`, временные файлы.

`.gitignore` уже исключает эти файлы. Проверка:

```sh
git status --ignored
git ls-files | grep -E 'oracle\.env$|\.gguf$' || true
```

Если секрет уже попал в коммит:

1. Смените пароль в Oracle.
2. Удалите файл из индекса: `git rm --cached <file>`.
3. Закоммитьте удаление.
4. При необходимости очистите историю через `git filter-repo` (сначала сделайте
   bundle-резервную копию).
5. Не отправляйте такой репозиторий на внешний remote.

### 10.11 Релиз

Чек-лист:

```sh
cd ~/MY/dev/vim_addon
./check.sh

# обновить CHANGELOG.md и VERSION
git add -A
git commit -m "chore: release v1.1.0"

git tag -a v1.1.0 -m "llama.vim 1.1.0"
git push origin main
git push origin --tags

git bundle create ~/MY/dev/llama-vim.bundle --all
```

Проверка релиза:

```sh
git switch --detach v1.1.0
./install.sh --force
# :LlamaSelfTest в Vim
git switch main
```

### 10.12 Запрет внешних remote

Политика репозитория:

- remote только локальный путь или отсутствует;
- никаких `github.com`, `gitlab.com` и других внешних адресов;
- `git push` только в локальный bare-репозиторий;
- передача на другую машину — `git bundle` или локальный носитель.

Проверка:

```sh
git remote -v
```

---

## 11. Ограничение текущей сборки

В `src/llama-ai` отсутствует `autoload/llama/review.vim`. Поэтому:

- `:LlamaReviewFile`
- `:LlamaReviewFunctions`
- `:LlamaReviewBatch`
- `<Leader>aw`, `<Leader>aU`, `<Leader>aV`

вызывают `E117: Unknown function`. Для review используйте `:LlamaReview` /
`<Leader>av` (функция под курсором или выделение).

Если нужен review файла целиком, используйте объединённую версию
`~/.vim/pack/llama/opt/llama-vim`, но не смешивайте её с установленными
`start/llama-ai` и `start/llama-oracle` без проверки.

---

## 12. Безопасность

- Плагин обращается только к `127.0.0.1`/`localhost`; `llama-server-ctl`
  отказывается работать с другим `LLAMA_HOST`.
- `webfetch` и `bash` по умолчанию включены. Для запрета выхода в интернет:
  `g:llama_ai_allow_web=0`, `g:llama_ai_allow_bash=0`.
- `write`/`edit` могут менять файлы, доступные пользователю. Если это не нужно,
  установите `g:llama_ai_enable_tools=0`.
- `oracle.env` должен иметь права `600`; пароль не попадает в аргументы
  процесса, но лежит в файле.
- Не добавляйте внешние Git-remote и не передавайте `oracle.env` вместе с
  исходниками.
