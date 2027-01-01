#!/bin/bash
# Снимки стекла: панель и таблетка блокировки над светлыми и тёмными «обоями»
# приложения (свои окна, настоящие обои не трогаются). Временные данные.
# Снимок экрана нужен потому, что системное стекло не рисуется в cacheDisplay.
# Использование: Scripts/glass-shots.sh <папка для снимков> [виды...]
# Виды: light dark (панель и таблетка), dark-island light-island, dark-panel, dark-ears light-ears, dark-charge dark-low, dark-currency, dark-timer dark-counting dark-alert dark-moved, dark-running dark-custom dark-both dark-long dark-longtab dark-allright.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${1:-$ROOT/build/glass}"
mkdir -p "$OUT"
cd "$ROOT" || exit 1
swift build >/dev/null 2>&1 || { echo "сборка не прошла"; exit 1; }
BIN="$(swift build --show-bin-path)/OdinsEye"
shift || true
STYLES=("$@"); [ ${#STYLES[@]} -eq 0 ] && STYLES=(light dark)
for style in "${STYLES[@]}"; do
  DATA="$(mktemp -d /tmp/odinseye-glass.XXXXXX)"
  ODINSEYE_SUPPORT_DIR="$DATA" "$BIN" --glass-preview "$style" >"$DATA/app.log" 2>&1 &
  APP=$!
  # Снимаем только полосу, которую приложение закрыло своими обоями, и только
  # после его метки: без метки на экране может быть что угодно чужое.
  for _ in $(seq 1 40); do [ -f "$DATA/glass-ready" ] && break; sleep 0.25; done
  if [ -f "$DATA/glass-ready" ]; then
    screencapture -x -R"$(cat "$DATA/glass-ready")" "$OUT/glass-$style.png"
    echo "снято: $OUT/glass-$style.png"
  else
    echo "FAIL: превью не встало ($style), снимок не сделан"; tail -5 "$DATA/app.log"
  fi
  kill $APP 2>/dev/null; wait $APP 2>/dev/null
  rm -rf "$DATA"
done
