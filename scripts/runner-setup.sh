#!/usr/bin/env bash
# Готовит GitHub-раннер (ubuntu-24.04) к сборке Android:
#   * чистит ненужное предустановленное ПО,
#   * включает swap,
#   * создаёт сжатый btrfs-образ и монтирует его в /aosp (TOP),
#   * ставит зависимости сборки и утилиту repo.
# Запускается один раз в начале каждого job'а (раннер всегда чистый).
set -euo pipefail

TOP=${TOP:-/aosp}
SWAP_GB=${SWAP_GB:-8}
RESERVE_GB=${RESERVE_GB:-7}

step() { echo; echo "==> $*"; }

step "Чистим ненужное ПО (освобождаем диск)"
sudo rm -rf \
  /usr/share/dotnet /usr/local/lib/android /opt/ghc /usr/local/.ghcup \
  /opt/hostedtoolcache /usr/share/swift /usr/local/share/boost /usr/local/julia* \
  /opt/az /usr/share/miniconda /usr/local/share/miniconda /opt/microsoft \
  /usr/local/share/powershell /usr/share/kotlin /usr/local/share/chromium \
  /opt/google/chrome* /usr/lib/firefox /usr/local/share/phantomjs* 2>/dev/null || true
sudo docker system prune -af --volumes >/dev/null 2>&1 || true
sudo apt-get clean

step "Ставим зависимости сборки"
export DEBIAN_FRONTEND=noninteractive
sudo apt-get update -qq
sudo apt-get install -y -qq \
  bc bison btrfs-progs build-essential ccache curl erofs-utils flex g++-multilib gcc-multilib \
  git-lfs gnupg gperf imagemagick kmod lib32readline-dev lib32z1-dev libdw-dev \
  libelf-dev libgnutls28-dev libsdl1.2-dev libssl-dev libxml2 libxml2-utils lz4 lzop \
  openjdk-17-jdk-headless pngcrush protobuf-compiler python-is-python3 \
  python3-protobuf rsync schedtool squashfs-tools xxd xsltproc zip zlib1g-dev zstd

step "Swap"
# Штатный swap раннера (/swapfile, /mnt/swapfile и т.п.) не трогаем — он пригодится.
# Добавляем свой swap-файл на /, чтобы -j4 не упал по памяти.
SWAP_FILE=/swapfile-a12s
sudo swapoff "$SWAP_FILE" 2>/dev/null || true
sudo rm -f "$SWAP_FILE" 2>/dev/null || true
ROOT_FREE=$(df --output=avail -BG / | tail -1 | tr -dc '0-9')
if [ "$ROOT_FREE" -ge 40 ] && [ "$SWAP_GB" -ge 2 ]; then
  MAX_SWAP=$(( ROOT_FREE / 5 ))
  if [ "$SWAP_GB" -gt "$MAX_SWAP" ]; then SWAP_GB=$MAX_SWAP; fi
  if ! sudo fallocate -l "${SWAP_GB}G" "$SWAP_FILE" 2>/dev/null; then
    sudo dd if=/dev/zero of="$SWAP_FILE" bs=1M count=$(( SWAP_GB * 1024 )) status=none
  fi
  sudo chmod 600 "$SWAP_FILE"
  sudo mkswap "$SWAP_FILE" >/dev/null
  sudo swapon "$SWAP_FILE"
  echo "добавлен swap на /: ${SWAP_GB}G ($SWAP_FILE)"
fi
swapon --show 2>/dev/null || true
free -h

step "Сжатый btrfs-образ для /aosp"
ROOT_FREE=$(df --output=avail -BG / | tail -1 | tr -dc '0-9')
IMG_GB=$(( ROOT_FREE - RESERVE_GB ))
echo "Свободно на /: ${ROOT_FREE}G, резерв: ${RESERVE_GB}G, образ: ${IMG_GB}G"
if [ "$IMG_GB" -lt 12 ]; then
  echo "::error::Мало места на диске раннера: свободно ${ROOT_FREE}G, образ вышел бы ${IMG_GB}G." >&2
  exit 1
fi
sudo rm -f /forge.img
if ! sudo fallocate -l "${IMG_GB}G" /forge.img 2>/dev/null; then
  sudo truncate -s "${IMG_GB}G" /forge.img
fi
sudo mkfs.btrfs -f /forge.img
sudo mkdir -p "$TOP"
sudo mount -o loop,compress-force=zstd:3,noatime /forge.img "$TOP"
sudo chown "$USER:$USER" "$TOP"
df -h /

step "Выбираем место для ccache"
CCACHE_DIR="$TOP/out/.ccache"
# На раннерах GitHub /mnt — отдельный временный диск (~14 ГБ, часть занята
# штатным swap). Если там свободно хотя бы 8 ГБ, держим ccache там:
# он не занимает место в образе /aosp.
if [ -d /mnt ] && [ "$(stat -c %d /mnt)" != "$(stat -c %d /)" ]; then
  MNT_FREE=$(df --output=avail -BG /mnt | tail -1 | tr -dc '0-9')
  echo "/mnt: отдельный диск, свободно ${MNT_FREE}G"
  if [ "$MNT_FREE" -ge 8 ]; then
    sudo rm -rf /mnt/ccache
    sudo mkdir -p /mnt/ccache
    sudo chown "$USER:$USER" /mnt/ccache
    CCACHE_DIR=/mnt/ccache
  fi
fi
echo "ccache будет храниться в $CCACHE_DIR"
if [ -n "${GITHUB_ENV:-}" ]; then
  echo "CCACHE_DIR=$CCACHE_DIR" >> "$GITHUB_ENV"
fi
export CCACHE_DIR

step "Ставим repo"
mkdir -p "$HOME/bin"
curl -fsSL https://storage.googleapis.com/git-repo-downloads/repo > "$HOME/bin/repo"
chmod +x "$HOME/bin/repo"
if [ -n "${GITHUB_PATH:-}" ]; then
  echo "$HOME/bin" >> "$GITHUB_PATH"
fi
export PATH="$HOME/bin:$PATH"
repo --version

git config --global user.name "github-actions"
git config --global user.email "github-actions@users.noreply.github.com"
git config --global color.ui false
git config --global trailer.changeid.key "Change-Id"
git lfs install --skip-repo
# нужно некоторым сборкам (unshare/bwrap и т.п.)
sudo sysctl -w kernel.apparmor_restrict_unprivileged_userns=0 >/dev/null 2>&1 || true

step "Итог"
df -h / "$TOP" /mnt 2>/dev/null || df -h / "$TOP"
free -h
echo "CPU: $(nproc)"
