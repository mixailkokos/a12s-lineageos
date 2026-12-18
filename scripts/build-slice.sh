#!/usr/bin/env bash
# Один «кусок» сборки: компилируем, пока не подойдёт дедлайн job'а.
# Если не успели — сохраняем ccache и запускаем следующий кусок (workflow).
# Если собрали — state=done, дальше publish.sh.
set -uo pipefail

TOP=${TOP:-/aosp}
LOS_VERSION=${LOS_VERSION:-22.2}
VARIANT=${VARIANT:-userdebug}
export CCACHE_DIR=${CCACHE_DIR:-$TOP/out/.ccache}
export USE_CCACHE=1
export CCACHE_EXEC=/usr/bin/ccache
export CCACHE_BASEDIR=$TOP
export CCACHE_COMPILERCHECK=content
export CCACHE_SLOPPINESS=time_macros

cd "$TOP" || exit 1
mkdir -p "$CCACHE_DIR"
ccache -M 6G >/dev/null 2>&1 || true
ccache -z >/dev/null 2>&1 || true

if [ -z "${DEADLINE:-}" ]; then
  DEADLINE=$(( $(date +%s) + 300 * 60 ))
fi
MIN=$(( (DEADLINE - $(date +%s)) / 60 ))
echo "==> Времени на компиляцию осталось: ~${MIN} мин (ветка ${LOS_VERSION}, вариант ${VARIANT})"

if [ "$MIN" -lt 25 ]; then
  echo "::error::После синхронизации почти не осталось времени (${MIN} мин). Перезапусти workflow вручную с тем же номером куска или большим." >&2
  exit 1
fi

# Внутренний bash без set -u: envsetup.sh не дружит с unbound-переменными.
timeout -s INT -k 5m "${MIN}m" bash -c '
  cd "$1" || exit 1
  source build/envsetup.sh
  breakfast a12s "$2" || exit 1
  m bacon -j"$(nproc)"
' _ "$TOP" "$VARIANT" 2>&1 | tee "$TOP/slice.log"
rc=${PIPESTATUS[0]}

echo "==> ccache:"
ccache -s 2>/dev/null | head -12 || true
MISS=$(ccache --print-stats 2>/dev/null | awk '$1 == "cache_miss" { print $2 + 0 }')
MISS=${MISS:-0}
echo "==> Код выхода: $rc, новых промахов ccache: $MISS"
df -h "$TOP" || true

OUT_FILE=${GITHUB_OUTPUT:-/dev/null}
if [ "$rc" -eq 0 ]; then
  echo "==> Сборка завершена успешно!"
  echo "state=done" >> "$OUT_FILE"
elif [ "$rc" -eq 124 ] || [ "$rc" -eq 137 ] || [ "$rc" -eq 130 ]; then
  # Время вышло. Даже если промахов ccache не было (например, время ушло на
  # Java/упаковку, которые ccache не кэширует), следующий кусок с тем же
  # кэшем пройдёт уже пройденное быстрее и продвинется дальше.
  # Число кусков ограничено max_slices в workflow.
  echo "==> Время вышло — продолжаем в следующем куске."
  echo "state=continue" >> "$OUT_FILE"
else
  echo "::error::Сборка упала с кодом $rc. Первая ошибка — в логе шага «Собираем» (или в артефакте log-...)." >&2
  exit "$rc"
fi
