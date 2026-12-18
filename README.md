# LineageOS для Galaxy A12 (SM-A127F / a12s)

Репозиторий-конструктор: собирает неофициальную **LineageOS 22.2 (Android 15)** для
Samsung Galaxy A12 **SM-A127F** (`a12s`) в **GitHub Actions**. Всё собирается в облаке —
телефон нужен только для прошивки.

> **Честно о статусе.** Манифесты, скрипты и патчи подготовлены и статически проверены
> (патчи чисто ложатся на пришпиленные коммиты, манифесты валидны), но сам пайплайн
> ещё не запускался в GitHub Actions и прошивка не проверялась на устройстве.
> Ветка LineageOS 22.2 для a12s у сообщества совсем свежая (декабрь 2026), поэтому
> возможны ошибки компиляции. На этот случай в workflow есть запасная ветка
> **24.0 (Android 16)**: там все патчи устройства применяются, и у сообщества уже есть
> собранные релизы LineageOS 24.0 для a12s.

## Что получится

- `lineage-22.2-…-a12s.zip` — прошивка для Lineage Recovery (sideload)
- `recovery.img`, `boot.img`, `dtbo.img`, `vbmeta.img` + `odin/*.tar` для Odin
- `SHA256SUMS-a12s.txt`
- Всё в разделе **Releases** (pre-release `a12s-los22.2-buildN`) и дублируется артефактом.

## Что нужно

- Аккаунт GitHub. Репозиторий лучше сделать **публичным**: на публичных репах Actions
  бесплатны и без лимита минут. На приватных каждый запуск тратит минуты (на бесплатном
  тарифе 2000 мин/мес, а один кусок сборки — до 6 часов).
- Телефон **SM-A127F** (не A125F — это другой процессор).
- Для прошивки: ПК с Odin (Windows) или Heimdall (Linux), кабель, `adb` (platform-tools).

## Как запустить сборку

1. Создай на GitHub **пустой публичный** репозиторий, например `a12s-lineageos`
   (без README, лицензии и .gitignore).
2. Залей туда эту папку. Она уже git-репозиторий с коммитом в ветке `main`:

   ```bash
   cd /storage/emulated/0/MargyCode/a12s-lineageos
   git remote add origin https://github.com/ТВОЙ_НИК/a12s-lineageos.git
   git push -u origin main
   ```

   Вместо пароля — personal access token GitHub с правом `repo` (или `gh auth login`).
   Можно загрузить и через веб-интерфейс GitHub, но тогда проверь, что загрузилась
   скрытая папка `.github/workflows/build.yml`.

3. В репозитории: **Settings → Actions → General → Workflow permissions** →
   **Read and write permissions** → **Save**. Без этого workflow не сможет создать
   Release и запустить следующий кусок сборки.
4. Вкладка **Actions** → workflow **«LineageOS для Galaxy A12 (a12s)»** →
   **Run workflow**:
   - Branch: `main`
   - lineage: `22.2`
   - variant: `userdebug` (по умолчанию; `user` — без root/debug)
   - slice: `1`, max_slices: `10`, fresh_ccache: выключено

   → **Run workflow**.
5. Жди. Первый запуск: подготовка раннера ~5 мин, синхронизация исходников ~15–30 мин,
   на весь кусок — до 315 мин (job живёт максимум ~6 часов). Если за кусок не успели, workflow сам сохранит ccache и
   запустит кусок 2 (и так до 10). Обычно хватает 1–3 кусков, то есть несколько часов.
   Не запускай сборку вручную параллельно.
6. Результат — в **Releases** (тег `a12s-los22.2-buildN`). Логи — в логе workflow и
   в артефактах `log-…`.

## Если что-то пошло не так

- **Упала компиляция** (шаг «Собираем», в логе `error:`): это баг ветки/дерева.
  Попробуй запустить workflow заново с `lineage: 24.0` — Android 16, запасной вариант
  (для него пришпилены совместимые camera/Aperture/graphics, все три патча ложатся).
- **«Почти не осталось времени»** после синхронизации: запусти workflow вручную,
  увеличив `slice` на 1 (ccache уже сохранён в релизе `ccache`).
- **«Достигнут лимит кусков»**: увеличь `max_slices` или запусти следующий кусок вручную.
- **Ошибка прав / 403 при создании релиза**: включи Workflow permissions (шаг 3).
- **Хочется собрать с нуля без кэша**: запусти с `fresh_ccache: true`; служебный
  релиз `ccache` можно удалить.
- **Про патчи**: они лежат в `device/samsung/a12s/patches`. В 22.2 применяется только
  `0003` (яркость HWC3): `0004` (camera HAL) и `0005` (Aperture) написаны под
  LineageOS 24.0 и на репозиториях 22.2 не применяются (проверено `git apply`),
  поэтому для 22.2 они пропускаются, камера работает на штатном HAL 22.2.
  В ветке 24.0 применяются все три.

## Прошивка (когда релиз готов)

> **Внимание.** Разблокировка загрузчика стирает все данные и навсегда зажигает Knox
> (0x1): Samsung Pay / Galaxy Pass, Secure Folder и подобное перестанут работать.
> Сделай бэкап. Схема ниже — стандартная для Samsung A12; если что-то непонятно,
> сверься с гайдом для a12s (4PDA / Telegram-сообщество). Ответственность за
> прошивку — на тебе.

1. **Разблокировка загрузчика.** Настройки → О телефоне → Сведения о ПО → 7 раз на
   «Номер сборки» → Для разработчиков → **«Разблокировка OEM»** вкл. (Если пункт серый —
   подключи Wi-Fi и аккаунт; иногда нужно до 7 дней после сброса.)
   Выключи телефон, зажми **Vol Down + Vol Up** и подключи USB к ПК → Download mode →
   долгое нажатие **Vol Up** → подтверди разблокировку (данные стёрты).
2. **Recovery.** Скачай из релиза `odin/a12s-recovery-odin.tar`. В Odin положи его в
   слот **AP**, в Options выключи **Auto Reboot**, прошей (Start). После `PASS`
   отключи USB и сразу зажми **Vol Up + Power** — должен открыться **Lineage Recovery**
   (если не зажать, стоковое рекавери может восстановиться).
3. **Формат данных.** В Lineage Recovery: **Factory reset → Format data / factory reset**
   (подтверди). Затем **Apply update → Apply from ADB**.
4. **Прошивка ROM.** На ПК:

   ```bash
   adb sideload lineage-22.2-…-a12s.zip
   ```

   `adb` — из platform-tools. Скрипт сам прошьёт boot, dtbo и vbmeta и поставит систему.
   Если zip разбит на части — сначала склей:
   `cat lineage-…-a12s.zip.part* > lineage-…-a12s.zip`.
5. Перезагрузи в систему. Первая загрузка — 10–20 минут.
   Если после рекавери телефон не грузится или ребутится — прошей в Odin (AP,
   Auto Reboot выкл.) `odin/a12s-vbmeta-odin.tar` и `odin/a12s-dtbo-odin.tar`,
   затем снова войди в рекавери.

GApps в сборку не входят. При желании ставь MindTheGapps для Android 15 отдельным
zip через sideload (обычно после первой загрузки системы или сразу после ROM).

## Что внутри

```
.github/workflows/build.yml   workflow сборки (GitHub Actions)
manifests/a12s-los22.2.xml    локальный манифест 22.2 (device/common/kernel/vendor + LineageOS deps)
manifests/a12s-los24.0.xml    то же для запасной 24.0
scripts/runner-setup.sh       очистка раннера, swap, сжатый btrfs-образ /aosp, зависимости
scripts/sync.sh               repo init / repo sync
scripts/apply-patches.sh      патчи устройства (0003; для 24.0 ещё 0004 и 0005)
scripts/ccache-store.sh       сохранение/восстановление ccache через служебный релиз
scripts/build-slice.sh        компиляция одного куска: breakfast a12s && m bacon
scripts/publish.sh            релиз, Odin-тары, контрольные суммы
```

## Как это устроено

- Обычный бесплатный раннер GitHub: 4 vCPU, 16 ГБ RAM и мало места на диске.
  `runner-setup.sh` удаляет предустановленный софт (Android SDK, .NET, GHC и т.п.),
  добавляет 8 ГБ swap, создаёт **btrfs-образ с zstd-сжатием** в `/aosp` и монтирует его;
  ccache хранится на отдельном временном диске `/mnt` (если там ≥8 ГБ свободно),
  иначе — в `/aosp/out/.ccache`.
- Job ограничен 6 часами, поэтому сборка разбита на **куски**: после каждого куска
  ccache упаковывается в служебный pre-release `ccache` (части по 1.9 ГБ), а
  `gh workflow run` запускает следующий кусок. `concurrency` не даёт кускам
  пересекаться, так что кэш не затрётся.
- Исходники: LineageOS `lineage-22.2`, device/common/kernel/vendor — репозитории
  `a12s-dev` (ветка `lineage-22.2-a12s`). Патчуемые репозитории пришпилены к
  проверенным коммитам, чтобы патчи не сломались от обновлений апстрима.
- Окружение: `ubuntu-24.04`, `actions/checkout@v7`, `actions/upload-artifact@v7`,
  JDK для сборки берётся из prebuilts AOSP (системный `openjdk-17` поставлен запасным
  для утилит). Зависимости — по официальному гайду LineageOS для 22.2/24.0.

## Локальная сборка на ПК (если есть 300+ ГБ и 16+ ГБ ОЗУ)

```bash
mkdir a12s && cd a12s
repo init -u https://github.com/LineageOS/android.git -b lineage-22.2 --git-lfs
mkdir -p .repo/local_manifests
cp /путь/до/a12s-lineageos/manifests/a12s-los22.2.xml .repo/local_manifests/a12s.xml
repo sync -c -j$(nproc) --no-clone-bundle --no-tags
TOP=$PWD LOS_VERSION=22.2 bash /путь/до/a12s-lineageos/scripts/apply-patches.sh
source build/envsetup.sh
breakfast a12s userdebug
m bacon -j$(nproc)
```

## Благодарности

- [a12s-dev](https://github.com/a12s-dev) — device tree, common, ядро, vendor blobs,
  local_manifests для A12s/M12.
- LineageOS, [samsungexynos850](https://github.com/samsungexynos850),
  galaxym12development — основы деревьев и ядра.
- [Bludgeonberry097/a12s-los-repo](https://github.com/Bludgeonberry097/a12s-los-repo) —
  идея цепочки сборок с btrfs-образом и ccache в релизе.
