#!/usr/bin/env bash
# Удаление llama.vim из ~/.vim/pack/llama/start.
# Конфиги по умолчанию сохраняются.
set -euo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
TARGET="${HOME}/.vim/pack/llama/start"
CONFIG_DIR="${HOME}/.config/llama-vim"
YES=0
PURGE_CONFIG=0

usage() {
  cat <<'EOF'
Использование: ./uninstall.sh [опции]

  --target DIR        откуда удалять (по умолчанию ~/.vim/pack/llama/start)
  --config-dir DIR    каталог конфигов (по умолчанию ~/.config/llama-vim)
  --yes               не спрашивать подтверждение
  --purge-config      удалить также каталог конфигов (опасно: там oracle.env)
  -h, --help          эта справка
EOF
}

die() {
  echo "ОШИБКА: $*" >&2
  exit 1
}

confirm() {
  local prompt="$1"
  if (( YES )); then
    return 0
  fi
  [[ -t 0 ]] || die "нет интерактивного ввода; используйте --yes"
  local ans
  read -r -p "$prompt [y/N] " ans || return 1
  [[ "$ans" =~ ^[Yy]$ ]]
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
    --yes)
      YES=1
      shift
      ;;
    --purge-config)
      PURGE_CONFIG=1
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
  dest="$TARGET/$name"
  if [[ ! -e "$dest" ]]; then
    echo "Не установлено: $dest"
    continue
  fi
  if ! confirm "Удалить $dest ?"; then
    echo "Пропущено: $dest"
    continue
  fi
  rm -rf -- "$dest"
  echo "Удалено: $dest"
done

if (( PURGE_CONFIG )); then
  if [[ -d "$CONFIG_DIR" ]]; then
    if confirm "Удалить каталог конфигов $CONFIG_DIR (включая oracle.env) ?"; then
      rm -rf -- "$CONFIG_DIR"
      echo "Удалено: $CONFIG_DIR"
    else
      echo "Конфиги сохранены: $CONFIG_DIR"
    fi
  else
    echo "Каталога конфигов нет: $CONFIG_DIR"
  fi
else
  echo "Конфиги сохранены: $CONFIG_DIR"
fi

echo "Готово."
