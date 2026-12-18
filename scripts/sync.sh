#!/usr/bin/env bash
# Инициализирует LineageOS нужной ветки и синхронизирует исходники
# вместе с локальным манифестом a12s.
set -euo pipefail

TOP=${TOP:-/aosp}
LOS_VERSION=${LOS_VERSION:-22.2}
REPO_DIR=${REPO_DIR:-$(pwd)}
REPO_INIT_ARGS=${REPO_INIT_ARGS:---depth=1}
MANIFEST="$REPO_DIR/manifests/a12s-los${LOS_VERSION}.xml"

if [ ! -f "$MANIFEST" ]; then
  echo "::error::Не найден манифест $MANIFEST" >&2
  exit 1
fi

cd "$TOP"

echo "==> repo init: LineageOS lineage-${LOS_VERSION} (${REPO_INIT_ARGS})"
# shellcheck disable=SC2086
repo init -u https://github.com/LineageOS/android.git -b "lineage-${LOS_VERSION}" \
  --git-lfs --no-clone-bundle $REPO_INIT_ARGS

mkdir -p .repo/local_manifests
rm -f .repo/local_manifests/*.xml
cp "$MANIFEST" .repo/local_manifests/a12s.xml

echo "==> repo sync (это самая долгая часть после компиляции: ~15-30 мин)"
repo sync -c -j8 -d --force-sync --no-tags --no-clone-bundle --optimized-fetch --prune

echo "==> Синхронизация завершена"
du -sh "$TOP" 2>/dev/null || true
