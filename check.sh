#!/usr/bin/env bash
# Проверка установки llama.vim. Ничего не меняет, сеть не использует,
# кроме health-check на localhost.
set -u

TARGET="${HOME}/.vim/pack/llama/start"
CONFIG_DIR="${HOME}/.config/llama-vim"
FAIL=0

ok()   { printf '  [OK]   %s\n' "$*"; }
warn() { printf '  [WARN] %s\n' "$*"; }
bad()  { printf '  [FAIL] %s\n' "$*"; FAIL=1; }

echo "== Vim =="
if command -v vim >/dev/null 2>&1; then
  vim --version | head -1 | sed 's/^/  /'
  version="$(vim --version)"
  for feature in job channel popupwin; do
    if grep -q "+$feature" <<<"$version"; then
      ok "+$feature"
    else
      bad "нет +$feature"
    fi
  done
else
  bad "vim не найден"
fi

echo
echo "== Внешние команды =="
for cmd in curl ctags grep timeout; do
  if command -v "$cmd" >/dev/null 2>&1; then
    ok "$cmd: $(command -v "$cmd")"
  else
    bad "$cmd не найден"
  fi
done
if command -v sqlplus >/dev/null 2>&1; then
  ok "sqlplus: $(command -v sqlplus)"
else
  warn "sqlplus не найден (Oracle будет недоступен)"
fi

echo
echo "== Файлы плагина =="
for name in llama-ai llama-oracle; do
  if [[ -d "$TARGET/$name" ]]; then
    ok "$TARGET/$name"
  else
    bad "нет $TARGET/$name"
  fi
done
for f in \
  "$TARGET/llama-ai/plugin/llama.vim" \
  "$TARGET/llama-ai/autoload/llama.vim" \
  "$TARGET/llama-ai/bin/llama-server-ctl" \
  "$TARGET/llama-oracle/plugin/llama.vim" \
  "$TARGET/llama-oracle/autoload/llama/oracle.vim"
do
  if [[ -f "$f" ]]; then
    ok "$f"
  else
    bad "нет $f"
  fi
done
for f in "$TARGET/llama-ai/bin/llama-server-ctl" "$TARGET/llama-ai/bin/llama-index.sh" \
         "$TARGET/llama-oracle/bin/llama-server-ctl" "$TARGET/llama-oracle/bin/llama-index.sh"; do
  if [[ -x "$f" ]]; then
    ok "исполняемый: $f"
  else
    warn "не исполняемый: $f"
  fi
done

echo
echo "== Конфиги =="
for f in llama.vim config.sh oracle.env; do
  if [[ -f "$CONFIG_DIR/$f" ]]; then
    ok "$CONFIG_DIR/$f"
  else
    warn "нет $CONFIG_DIR/$f"
  fi
done

if [[ -f "$CONFIG_DIR/oracle.env" ]]; then
  mode="$(stat -c '%a' "$CONFIG_DIR/oracle.env" 2>/dev/null || echo '?')"
  case "$mode" in
    600|400) ok "права oracle.env: $mode" ;;
    *) warn "права oracle.env: $mode (нужно 600)" ;;
  esac
  if grep -qE '@//?(127\.0\.0\.1|localhost):' "$CONFIG_DIR/oracle.env"; then
    ok "Oracle настроен на localhost"
  else
    warn "в oracle.env не найден localhost"
  fi
fi

if [[ -f "$CONFIG_DIR/llama.vim" ]]; then
  if grep -qE '^[[:space:]]*let[[:space:]]+g:llama_ai_allow_web[[:space:]]*=[[:space:]]*0' "$CONFIG_DIR/llama.vim"; then
    ok "webfetch запрещён"
  else
    warn "g:llama_ai_allow_web не равен 0 (по умолчанию разрешён webfetch)"
  fi
  if grep -qE '^[[:space:]]*let[[:space:]]+g:llama_ai_allow_bash[[:space:]]*=[[:space:]]*0' "$CONFIG_DIR/llama.vim"; then
    ok "bash-инструмент запрещён"
  else
    warn "g:llama_ai_allow_bash не равен 0 (по умолчанию разрешён bash)"
  fi
  if grep -qE '^[[:space:]]*let[[:space:]]+g:llama_allow_remote[[:space:]]*=[[:space:]]*1' "$CONFIG_DIR/llama.vim"; then
    bad "g:llama_allow_remote = 1 (разрешён не-localhost)"
  else
    ok "g:llama_allow_remote не включён"
  fi
fi

if [[ -f "$CONFIG_DIR/config.sh" ]]; then
  host="$(sed -n 's/^[[:space:]]*LLAMA_HOST=//p' "$CONFIG_DIR/config.sh" | tail -1 | tr -d "'\"")"
  case "$host" in
    127.0.0.1|localhost|::1) ok "LLAMA_HOST=$host" ;;
    '') warn "LLAMA_HOST не найден в config.sh" ;;
    *) bad "LLAMA_HOST=$host (нужен только localhost)" ;;
  esac
fi

echo
echo "== llama-server =="
PORT="8080"
if [[ -f "$CONFIG_DIR/config.sh" ]]; then
  cfg_port="$(sed -n 's/^[[:space:]]*LLAMA_PORT=//p' "$CONFIG_DIR/config.sh" | tail -1 | tr -d "'\"")"
  if [[ "$cfg_port" =~ ^[0-9]+$ ]]; then
    PORT="$cfg_port"
  fi
fi
if command -v curl >/dev/null 2>&1; then
  if curl -sf --max-time 2 "http://127.0.0.1:${PORT}/health" >/dev/null 2>&1; then
    ok "health: http://127.0.0.1:${PORT}/health"
  else
    warn "сервер не запущен (это нормально до первого запроса)"
  fi
else
  warn "curl нет, health-check пропущен"
fi

echo
if (( FAIL )); then
  echo "Итог: есть ошибки."
  exit 1
fi
echo "Итог: критических ошибок нет."
