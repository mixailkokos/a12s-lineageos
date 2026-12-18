#!/usr/bin/env bash
# Публикует готовую сборку: GitHub Release (pre-release) + файлы для Odin.
set -euo pipefail

TOP=${TOP:-/aosp}
LOS_VERSION=${LOS_VERSION:-22.2}
VARIANT=${VARIANT:-userdebug}
OUT="$TOP/out/target/product/a12s"
REL_DIR="$TOP/rel"
NOTES="$TOP/release-notes.md"

cd "$OUT"

# Ищем именно flashable zip: lineage-<версия>-<дата>-...-a12s.zip
ZIP=$(ls -t lineage-"${LOS_VERSION}"-*.zip 2>/dev/null | grep -E 'a12s\.zip$' | head -1 || true)
if [ -z "$ZIP" ]; then
  echo "::error::В $OUT не найден lineage-${LOS_VERSION}-...-a12s.zip" >&2
  ls -la "$OUT" | head -40 >&2
  exit 1
fi
echo "==> Найден ROM: $ZIP ($(du -h "$ZIP" | cut -f1))"

rm -rf "$REL_DIR"
mkdir -p "$REL_DIR/odin"

# Сама прошивка
cp "$ZIP" "$REL_DIR/"

# Образы разделов: кладём и как .img, и как .tar для Odin (слот AP)
for img in recovery boot dtbo vbmeta; do
  [ -f "$img.img" ] || continue
  cp "$img.img" "$REL_DIR/"
  tar -C "$OUT" -cf "$REL_DIR/odin/a12s-${img}-odin.tar" "$img.img"
done

# GitHub Release не принимает файлы больше 2 ГБ — режем крупные на части
for f in "$REL_DIR"/*; do
  [ -f "$f" ] || continue
  sz=$(stat -c%s "$f")
  if [ "$sz" -gt 1900000000 ]; then
    echo "==> Режем $(basename "$f") на части по 1.9 ГБ"
    split -b 1900M -d "$f" "$f.part"
    rm -f "$f"
  fi
done

# Контрольные суммы
(
  cd "$REL_DIR"
  find . -type f ! -name 'SHA256SUMS-a12s.txt' -printf '%P\n' | sort \
    | xargs -d '\n' sha256sum > SHA256SUMS-a12s.txt
)

TAG="a12s-los${LOS_VERSION}-build${GITHUB_RUN_NUMBER:-local}"
TITLE="LineageOS ${LOS_VERSION} (неофициальная) для Galaxy A12 — сборка #${GITHUB_RUN_NUMBER:-local}"

{
  echo "Неофициальная сборка **LineageOS ${LOS_VERSION}** (${VARIANT}) для Samsung Galaxy A12 (SM-A127F, a12s)."
  echo
  echo "- Собрано: $(date -u '+%Y-%m-%d %H:%M UTC')"
  echo "- Workflow run: ${GITHUB_SERVER_URL:-https://github.com}/${GITHUB_REPOSITORY:-}/actions/runs/${GITHUB_RUN_ID:-}"
  echo "- ROM: \`${ZIP}\`"
  [ -f "$REL_DIR/recovery.img" ] && echo "- Recovery: \`recovery.img\` (или \`odin/a12s-recovery-odin.tar\` для Odin, слот AP)"
  echo
  echo "### Установка (кратко)"
  echo "1. Разблокируй загрузчик (OEM unlocking во «Для разработчиков» + Download mode). Данные будут стёрты, Knox сработает (0x1)."
  echo "2. Прошей \`odin/a12s-recovery-odin.tar\` в Odin (слот AP, Auto Reboot выключить). Сразу после прошивки зажми Vol Up + Power и войди в Lineage Recovery."
  echo "3. В рекавери: Factory reset → Format data, затем Apply update → Apply from ADB."
  echo "4. На ПК: \`adb sideload ${ZIP}\`. Дождись окончания и перезагрузи."
  echo
  echo "Если телефон не загружается после рекавери — прошей \`odin/a12s-vbmeta-odin.tar\` и \`odin/a12s-dtbo-odin.tar\` в слот AP."
  echo
  echo "**Сборка не тестировалась на устройстве.** Ставь на свой риск. Подробности и нюансы — в README репозитория."
  echo
  echo "### Файлы"
  ( cd "$REL_DIR" && find . -type f -printf '- %P (%s байт)\n' | sort )
  echo
  echo "Контрольные суммы: \`SHA256SUMS-a12s.txt\`. Если zip разбит на части — склей: \`cat ${ZIP}.part* > ${ZIP}\` (то же для \`.img\`)."
} > "$NOTES"

# Собираем список всех файлов релиза (включая odin/*.tar)
mapfile -d '' FILES < <(find "$REL_DIR" -type f -print0 | sort -z)
if [ "${#FILES[@]}" -eq 0 ]; then
  echo "::error::Нет файлов для публикации в $REL_DIR" >&2
  exit 1
fi

echo "==> Создаём релиз $TAG (${#FILES[@]} файлов)"
if gh release view "$TAG" >/dev/null 2>&1; then
  echo "Релиз $TAG уже существует — обновляем ассеты"
  for a in $(gh release view "$TAG" --json assets -q '.assets[].name'); do
    gh release delete-asset "$TAG" "$a" -y >/dev/null 2>&1 || true
  done
  gh release upload "$TAG" "${FILES[@]}" --clobber
else
  gh release create "$TAG" "${FILES[@]}" \
    --prerelease \
    --target "${GITHUB_SHA:-main}" \
    --title "$TITLE" \
    --notes-file "$NOTES"
fi

echo "==> Готово: ${GITHUB_SERVER_URL:-https://github.com}/${GITHUB_REPOSITORY:-}/releases/tag/$TAG"
