#!/usr/bin/env bash
# Сохраняет и восстанавливает ccache между «кусками» сборки через
# GitHub Release с тегом "ccache" (файлы режутся на части по 1.9 ГБ).
#
#   ccache-store.sh restore
#   ccache-store.sh save
set -euo pipefail

TOP=${TOP:-/aosp}
CCACHE_DIR=${CCACHE_DIR:-$TOP/out/.ccache}
CCACHE_EXEC=${CCACHE_EXEC:-/usr/bin/ccache}
PARTS_DIR=${PARTS_DIR:-${GITHUB_WORKSPACE:-$HOME}/.cc-parts}
RELEASE_TAG="ccache"

export CCACHE_DIR CCACHE_EXEC
mkdir -p "$(dirname "$CCACHE_DIR")"

case "${1:-}" in
  restore)
    rm -rf "$PARTS_DIR"
    mkdir -p "$PARTS_DIR"
    if gh release download "$RELEASE_TAG" -D "$PARTS_DIR" -p 'ccache.*' 2>/dev/null; then
      count=$(find "$PARTS_DIR" -maxdepth 1 -type f -name 'ccache.*' | wc -l)
      if [ "$count" -gt 0 ]; then
        echo "==> Восстанавливаем ccache из релиза '$RELEASE_TAG' ($count частей)"
        find "$PARTS_DIR" -maxdepth 1 -type f -name 'ccache.*' -print0 \
          | sort -z | xargs -0 cat | zstd -d | tar -x -C "$(dirname "$CCACHE_DIR")"
        ccache -s 2>/dev/null | head -12 || true
      fi
    else
      echo "==> Сохранённого ccache пока нет — первая сборка начинается с нуля"
    fi
    rm -rf "$PARTS_DIR"
    ;;

  save)
    if [ ! -d "$CCACHE_DIR" ] || [ -z "$(ls -A "$CCACHE_DIR" 2>/dev/null)" ]; then
      echo "==> ccache пуст — сохранять нечего"
      exit 0
    fi
    export CCACHE_DIR
    "$CCACHE_EXEC" -c >/dev/null 2>&1 || true

    size_raw=$(du -sh "$CCACHE_DIR" | awk '{print $1}')
    echo "==> Упаковываем ccache ($size_raw) в релиз '$RELEASE_TAG'"
    rm -rf "$PARTS_DIR"
    mkdir -p "$PARTS_DIR"
    tar -C "$(dirname "$CCACHE_DIR")" -c "$(basename "$CCACHE_DIR")" \
      | zstd -T0 -3 | split -b 1900M -d - "$PARTS_DIR/ccache."

    if ! gh release view "$RELEASE_TAG" >/dev/null 2>&1; then
      gh release create "$RELEASE_TAG" \
        --prerelease \
        --title "ccache (служебный релиз)" \
        --notes "Кэш компиляции ccache для цепочки сборок LineageOS. Служебный релиз: не удаляйте его, пока собирается прошивка."
    fi
    # Заменяем старые части новыми
    for asset in $(gh release view "$RELEASE_TAG" --json assets -q '.assets[].name'); do
      gh release delete-asset "$RELEASE_TAG" "$asset" -y >/dev/null 2>&1 || true
    done
    gh release upload "$RELEASE_TAG" "$PARTS_DIR"/ccache.* --clobber
    rm -rf "$PARTS_DIR"
    echo "==> ccache сохранён"
    ;;

  *)
    echo "Использование: $0 restore|save" >&2
    exit 2
    ;;
esac
