#!/usr/bin/env bash
# Применяет патчи из device/samsung/a12s/patches.
#
# Что проверено на 18.12.2026:
#   0003-hwc3-fix-brightness-underflow.patch — ложится и на 22.2, и на 24.0.
#   0004-camera-n23-a12s-gc5035-sr846.patch  — написан под camera HAL LineageOS 24.0,
#   0005-aperture-mfnr-ltm-low-fps.patch     — написан под Aperture LineageOS 24.0;
#                                              на ветках 22.2 оба НЕ применяются,
#                                              поэтому для 22.2 пропускаются.
set -euo pipefail

TOP=${TOP:-/aosp}
LOS_VERSION=${LOS_VERSION:-22.2}
cd "$TOP"

PDIR="device/samsung/a12s/patches"

apply_one() {
  local repo="$1"
  local patch="$TOP/$PDIR/$2"

  if [ ! -d "$repo" ]; then
    echo "::error::Нет каталога $repo — синхронизация неполная?" >&2
    exit 1
  fi
  if [ ! -f "$patch" ]; then
    echo "::error::Нет файла патча $patch" >&2
    exit 1
  fi

  if git -C "$repo" apply --reverse --check "$patch" 2>/dev/null; then
    echo "Уже применён: $(basename "$patch")"
    return 0
  fi

  if git -C "$repo" apply "$patch"; then
    echo "Применён: $(basename "$patch") -> $repo"
  else
    echo "::error::Патч $(basename "$patch") не лёг на $repo. Скорее всего, апстрим изменился — смотри лог выше." >&2
    exit 1
  fi
}

apply_one "hardware/samsung_slsi-linaro/graphics" "0003-hwc3-fix-brightness-underflow.patch"

if [ "$LOS_VERSION" = "24.0" ]; then
  apply_one "hardware/samsung_slsi-linaro/camera" "0004-camera-n23-a12s-gc5035-sr846.patch"
  apply_one "packages/apps/Aperture" "0005-aperture-mfnr-ltm-low-fps.patch"
else
  echo "Пропускаю 0004 (camera HAL) и 0005 (Aperture): они от LineageOS 24.0 и не применяются к ${LOS_VERSION}."
  echo "Камера в сборке 22.2 использует штатный HAL LineageOS 22.2."
fi
