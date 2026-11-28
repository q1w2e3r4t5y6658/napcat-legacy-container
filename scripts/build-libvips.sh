#!/usr/bin/env bash
# 自编译 libvips（关闭 AVX / SSE4），用于替换 QQ 自带的 AVX 版本。
# 产物输出到 ./out/vips，可直接 COPY 进镜像，或拷贝到运行中的容器。
set -euo pipefail

VIPS_VERSION="${VIPS_VERSION:-8.12.1}"
OUT="${OUT:-$(pwd)/out}"
BUILDER="${BUILDER:-vips-builder}"

mkdir -p "$OUT"
docker rm -f "$BUILDER" >/dev/null 2>&1 || true

# 与目标镜像保持同一 glibc 版本，否则 .so 可能加载失败
docker run -d --name "$BUILDER" -v "${OUT}:/out" ubuntu:22.04 sleep infinity >/dev/null

docker exec "$BUILDER" bash -c '
set -euo pipefail
apt-get update -qq
DEBIAN_FRONTEND=noninteractive apt-get install -y -qq \
  build-essential pkg-config wget ca-certificates \
  libglib2.0-dev libexpat1-dev libjpeg-turbo8-dev libpng-dev libtiff-dev \
  libwebp-dev libgif-dev liblcms2-dev libfftw3-dev liborc-0.4-dev \
  libxml2-dev libpango1.0-dev >/dev/null
'

# 关键：-march=x86-64 保证只用 SSE2 基线；其余显式关闭
CFLAGS="-O2 -march=x86-64 -mtune=generic -mno-avx -mno-avx2 -mno-fma -mno-sse4.1 -mno-sse4.2"

docker exec -e CFLAGS="$CFLAGS" -e CXXFLAGS="$CFLAGS" -e V="$VIPS_VERSION" "$BUILDER" bash -c '
set -euo pipefail
cd /tmp
wget -q "https://github.com/libvips/libvips/releases/download/v${V}/vips-${V}.tar.gz"
tar xzf "vips-${V}.tar.gz"
cd "vips-${V}"
./configure --prefix=/out/vips --disable-static --disable-dependency-tracking >/dev/null
make -j"$(nproc)" >/dev/null
make install >/dev/null
'

# 验证：AVX 指令必须是 0
docker exec "$BUILDER" bash -c '
apt-get install -y -qq binutils >/dev/null 2>&1 || true
for f in /out/vips/lib/libvips*.so.42*; do
  [ -e "$f" ] || continue
  n=$(objdump -d --no-show-raw-insn "$f" 2>/dev/null | grep -c "%ymm" || true)
  echo "$(basename "$f") AVX=$n"
done
'

docker rm -f "$BUILDER" >/dev/null
echo "done -> ${OUT}/vips"
