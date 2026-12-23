#!/usr/bin/env bash
# Установка llama.vim в ~/.vim/pack/llama/start.
# Root не требуется. Внешняя сеть не используется.
set -euo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
TARGET="${HOME}/.vim/pack/llama/start"
CONFIG_DIR="${HOME}/.config/llama-vim"
FORCE=0
DRY_RUN=0
WITH_CONFIG=1

usage() {
  cat <<'EOF'
Использование: ./install.sh [опции]

  --target DIR        куда ставить плагины (по умолчанию ~/.vim/pack/llama/start)
  --config-dir DIR    каталог конфигов (по умолчанию ~/.config/llama-vim)
  --force             заменить уже установленные каталоги, сделав backup
  --no-config         не создавать конфиги из шаблонов
  --dry-run           показать действия, ничего не менять
  -h, --help          эта справка

Существующие конфиги никогда не перезаписываются.
EOF
}

die() {
  echo "ОШИБКА: $*" >&2
  exit 1
}

run() {
  if (( DRY_RUN )); then
    printf '[dry-run]'
    printf ' %q' "$@"
    printf '\n'
  else
    "$@"
  fi
}

while (($#)); do
  case "$1" in
    --target)
      (($# >= 2)) || die "для --target нужен путь"
      TARGET="$2"
      shift 2
      ;;
    --config-dir)
      (($# >= 2)) || die "для --config-dir нужен путь"
      CONFIG_DIR="$2"
      shift 2
      ;;
    --force)
      FORCE=1
      shift
      ;;
    --no-config)
      WITH_CONFIG=0
      shift
      ;;
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      usage >&2
      die "неизвестный аргумент: $1"
      ;;
  esac
done

TARGET="${TARGET%/}"
CONFIG_DIR="${CONFIG_DIR%/}"

[[ "$TARGET" == /* && "$TARGET" != "/" ]] || die "target должен быть абсолютным путём и не быть /: $TARGET"
[[ "$CONFIG_DIR" == /* && "$CONFIG_DIR" != "/" ]] || die "config-dir должен быть абсолютным путём и не быть /: $CONFIG_DIR"

case "$TARGET/" in
  "$REPO_DIR/"*) die "target не должен находиться внутри репозитория: $TARGET" ;;
esac

for name in llama-ai llama-oracle; do
  [[ -d "$REPO_DIR/src/$name" ]] || die "нет исходников: $REPO_DIR/src/$name"
done

[[ -f "$REPO_DIR/config/llama.vim.example" ]] || die "нет config/llama.vim.example"
[[ -f "$REPO_DIR/config/config.sh.example" ]] || die "нет config/config.sh.example"
[[ -f "$REPO_DIR/config/oracle.env.example" ]] || die "нет config/oracle.env.example"

STAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP_DIR="$(dirname "$TARGET")/backups/$STAMP"

echo "Репозиторий : $REPO_DIR"
echo "Плагины     : $TARGET"
echo "Конфиги     : $CONFIG_DIR"
if (( DRY_RUN )); then
  echo "Режим       : dry-run"
fi

install_component() {
  local name="$1"
  local src="$REPO_DIR/src/$name"
  local dest="$TARGET/$name"

  if [[ -e "$dest" ]]; then
    if (( ! FORCE )); then
      echo "Уже существует: $dest" >&2
      echo "Используйте --force: старая версия будет перемещена в $BACKUP_DIR" >&2
      exit 1
    fi
    run mkdir -p "$BACKUP_DIR"
    run mv "$dest" "$BACKUP_DIR/$name"
    echo "Старая версия перемещена: $BACKUP_DIR/$name"
  fi

  run mkdir -p "$dest"
  run cp -a "$src/." "$dest/"
  run chmod 755 "$dest/bin/llama-server-ctl" "$dest/bin/llama-index.sh"
  echo "Установлен: $dest"
}

install_config() {
  local src="$1"
  local dest="$2"
  local mode="$3"

  if [[ -e "$dest" ]]; then
    echo "Оставлен существующий конфиг: $dest"
    return 0
  fi
  run install -m "$mode" "$src" "$dest"
  echo "Создан конфиг: $dest"
}

run mkdir -p "$TARGET"
install_component llama-ai
install_component llama-oracle

if (( WITH_CONFIG )); then
  run mkdir -p "$CONFIG_DIR"
  install_config "$REPO_DIR/config/llama.vim.example"  "$CONFIG_DIR/llama.vim"   644
  install_config "$REPO_DIR/config/config.sh.example"  "$CONFIG_DIR/config.sh"   644
  install_config "$REPO_DIR/config/oracle.env.example" "$CONFIG_DIR/oracle.env"  600
fi

# Перестроить helptags. Vim запускается без пользовательского конфига.
if command -v vim >/dev/null 2>&1; then
  for d in "$TARGET/llama-ai/doc" "$TARGET/llama-oracle/doc"; do
    [[ -d "$d" ]] || continue
    if (( DRY_RUN )); then
      echo "[dry-run] helptags $d"
    else
      if ! ( cd "$d" && vim -Nu NONE -es -c 'helptags .' -c q ); then
        echo "ПРЕДУПРЕЖДЕНИЕ: не удалось перестроить helptags в $d" >&2
      fi
    fi
  done
else
  echo "ПРЕДУПРЕЖДЕНИЕ: vim не найден, helptags не перестроены" >&2
fi

cat <<EOF

Готово.

Дальше:
  1. Проверьте пути и модель:   $CONFIG_DIR/config.sh
  2. Проверьте Oracle:          $CONFIG_DIR/oracle.env
     Обязательно:               chmod 600 $CONFIG_DIR/oracle.env
  3. Перезапустите Vim.
  4. Проверка:                  :LlamaSelfTest
                                :LlamaStatus
  5. Полная проверка:           $REPO_DIR/check.sh

Если конфиги уже существовали, они не изменены. Для требования
«ничего не уходит в интернет» в llama.vim должны быть:
  let g:llama_ai_allow_web  = 0
  let g:llama_ai_allow_bash = 0
EOF
