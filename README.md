# llama.vim — локальный llama.cpp в Vim

Репозиторий исходников и установочных материалов для плагина Vim, который
работает с локальным `llama-server` из llama.cpp. Без облачных API, телеметрии
и передачи кода во внешнюю сеть.

Плагин состоит из двух пакетов:

| Каталог | Назначение |
|---|---|
| `src/llama-ai` | чат, explain/review/fix/refactor/doc/tests, автодополнение, индекс, инструменты, управление сервером |
| `src/llama-oracle` | Oracle: SQL, кэш схемы, restore, компиляция |

Дополнительно в репозитории:

| Файл/каталог | Назначение |
|---|---|
| `INSTALL.md` | руководство по установке, развёртыванию и работе с версиями Git |
| `docs/instruction_manual.txt` | руководство по командам и параметрам плагина |
| `config/*.example` | шаблоны конфигурации без секретов |
| `install.sh`, `uninstall.sh`, `check.sh` | установка, удаление, проверка |
| `Makefile` | короткие команды `make install/check/uninstall/tag` |
| `VERSION`, `CHANGELOG.md` | текущая версия и история изменений |

## Быстрая установка

```sh
cd ~/MY/dev/vim_addon
./install.sh
```

Скрипт:

- копирует `src/llama-ai` и `src/llama-oracle` в `~/.vim/pack/llama/start/`;
- выставляет права на `bin/*`;
- перестраивает `helptags`;
- создаёт `~/.config/llama-vim/{llama.vim,config.sh,oracle.env}` из шаблонов,
  **только если этих файлов ещё нет**;
- не перезаписывает существующие конфиги и не требует root.

После установки:

1. Исправьте `~/.config/llama-vim/config.sh` — пути к `llama-server` и моделям.
2. Исправьте `~/.config/llama-vim/oracle.env` — подключение к локальному Oracle.
3. Выполните `chmod 600 ~/.config/llama-vim/oracle.env`.
4. Перезапустите Vim и проверьте: `:LlamaSelfTest`.

Подробности, обновление, удаление, перенос без сети и Git-версии — в
[`INSTALL.md`](INSTALL.md).

## Приватность

Плагин обращается только к `127.0.0.1`/`localhost`. Но модель получает
инструменты `bash` и `webfetch`, которые по умолчанию включены. Для режима
«ничего не уходит в интернет» в `~/.config/llama-vim/llama.vim` должны быть:

```vim
let g:llama_ai_allow_web  = 0
let g:llama_ai_allow_bash = 0
```

Шаблон `config/llama.vim.example` уже содержит эти строки. Если конфиг уже
существовал, `install.sh` его не меняет — проверьте вручную:

```vim
:echo get(g:,'llama_ai_allow_web',1) get(g:,'llama_ai_allow_bash',1)
```

Ожидается `0 0`.

## Версии

Текущая версия: `1.0.0` (тег `v1.0.0`).

Модель версионирования, теги, ветки, локальный bare-репозиторий, `git bundle`
и откат описаны в разделе **«Работа с версиями Git»** файла `INSTALL.md`.

Внешние remote не добавляются: история и исходники остаются локальными.

## Ограничение текущей сборки

В `src/llama-ai` нет `autoload/llama/review.vim`, поэтому команды
`:LlamaReviewFile`, `:LlamaReviewFunctions`, `:LlamaReviewBatch` и клавиши
`<Leader>aw`, `<Leader>aU`, `<Leader>aV` вызывают `E117`. Для review
используйте `:LlamaReview` / `<Leader>av`.

## Лицензия

Используйте свободно в своих проектах.



-------------------------- синхронизация изменений и коммит

rsync -av --exclude='.git' ~/.config/llama-vim ~/MY/dev/vim_addon/config

rsync -av --exclude='.git' ~/.vim/pack/llama/start/ ~/MY/dev/vim_addon/src/ && git -C ~/MY/dev/vim_addon add -A && git -C ~/MY/dev/vim_addon commit -m "добавление инструмента delete"



проверка

git -C ~/MY/dev/vim_addon log -1 --stat

commit eebf0f09da234093a96479f170f3340aa0ce41ce (HEAD -> main)
Author: vmark <vmark@localhost>
Date:   Wed Dec 16 18:37:24 2026 +0700

    добавление инструмента delete

 src/llama-ai/autoload/llama/tools.vim | 11 +++++++++++
 1 file changed, 11 insertions(+)



Для проверки, что содержимое совпадает с установленным плагином (подставьте фактический путь внутри  репозитория, если код лежит не в корне):
     diff -rq --exclude='.git' ~/.vim/pack/llama/start/ ~/MY/dev/vim_addon/src/

