#!/usr/bin/env bash
# llama-index.sh — построение локального индекса проекта для llama.vim.
# Только чтение файлов проекта и запись в <root>/.llama. Сеть не используется.
#
#   llama-index.sh <project-root> [output-dir]
#
# Создаёт:
#   .llama/tags      — universal-ctags (C, C++, SQL)
#   .llama/files.txt — список исходников
#   .llama/map.md    — карта «файл → ключевые символы»
set -euo pipefail

ROOT="${1:?использование: llama-index.sh <project-root> [output-dir]}"
ROOT="$(cd "$ROOT" && pwd)"
OUT="${2:-$ROOT/.llama}"
mkdir -p "$OUT"

CTAGS="${CTAGS:-ctags}"
MAX_MAP_FILES="${LLAMA_MAP_FILES:-600}"
EXCLUDES="${LLAMA_INDEX_EXCLUDES:-build .git .svn .hg .llama Objs CMakeFiles node_modules __pycache__ .cache .idea .qtc_clangd}"

command -v "$CTAGS" >/dev/null || { echo "ОШИБКА: не найден ctags" >&2; exit 1; }

exclude_args=()
for e in $EXCLUDES; do exclude_args+=(--exclude="$e"); done

echo "[1/3] список файлов..."
find_excl=()
for e in $EXCLUDES; do find_excl+=(-not -path "*/$e/*"); done
find "$ROOT" -type f \
  \( -name '*.c' -o -name '*.h' -o -name '*.cc' -o -name '*.cpp' -o -name '*.cxx' \
     -o -name '*.hpp' -o -name '*.hh' -o -name '*.hxx' -o -name '*.inl' \
     -o -name '*.sql' -o -name '*.pkb' -o -name '*.pks' -o -name '*.pls' \
     -o -name '*.prc' -o -name '*.fnc' -o -name '*.trg' -o -name '*.typ' -o -name '*.tyb' \) \
  -not -path "$OUT/*" "${find_excl[@]}" \
  | sort > "$OUT/files.txt"
echo "      файлов: $(wc -l < "$OUT/files.txt")"

echo "[2/3] ctags..."
cd "$ROOT"
"$CTAGS" -f "$OUT/tags" -R \
  --quiet=yes \
  --tag-relative=no \
  --fields=+niaS --fields=+K \
  --extras=+q \
  --c++-kinds=+plcfghstuvx \
  --c-kinds=+px \
  --c++-types=+px --c-types=+px \
  --languages=C,C++,SQL \
  "${exclude_args[@]}" \
  "$ROOT" 2> "$OUT/ctags.err" || {
    echo "ПРЕДУПРЕЖДЕНИЕ: ctags завершился с ошибкой, см. $OUT/ctags.err" >&2
  }
echo "      тегов: $(wc -l < "$OUT/tags" 2>/dev/null || echo 0)"

echo "[3/3] карта проекта..."
awk -F'\t' '
  $1 ~ /^[A-Za-z_~][A-Za-z0-9_:~<>]*$/ {
    f=$2
    if (f == "" || f ~ /\.(sql|pkb|pks|pls|prc|fnc|trg|typ|tyb)$/) next
    if (count[f] >= 7) next
    if (seen[f SUBSEP $1]++) next
    syms[f] = syms[f] (syms[f] == "" ? "" : ", ") $1
    count[f]++
    files[f]=1
  }
  END { for (f in files) print count[f] "\t" f "\t" syms[f] }
' "$OUT/tags" | sort -t$'\t' -k1,1nr > "$OUT/map.sorted"
# head закрывает pipe раньше, и на большом проекте sort получает SIGPIPE:
# с pipefail это давало код 141. Поэтому сначала сортируем целиком.
head -n "$MAX_MAP_FILES" "$OUT/map.sorted" > "$OUT/map.tsv"
rm -f "$OUT/map.sorted"

{
  echo "# Карта проекта"
  echo
  echo "- корень: \`$ROOT\`"
  echo "- исходников: $(wc -l < "$OUT/files.txt")"
  echo "- тегов: $(wc -l < "$OUT/tags" 2>/dev/null || echo 0)"
  echo "- карта: top $MAX_MAP_FILES файлов"
  echo
  echo "## Файлы и ключевые символы"
  echo '```'
  awk -F'\t' '{ printf "%s: %s\n", $2, $3 }' "$OUT/map.tsv"
  echo '```'
} > "$OUT/map.md"

echo "Готово: $OUT/tags, $OUT/files.txt, $OUT/map.md"
