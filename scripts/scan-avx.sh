#!/usr/bin/env bash
# 扫描某个镜像/容器里所有原生库，统计 AVX 指令数量。
# 用法: ./scan-avx.sh <image-or-container>
set -euo pipefail
TARGET="${1:?usage: scan-avx.sh <image|container>}"
TMP="avx-scan-$$"

docker run -d --name "$TMP" --entrypoint /bin/bash "$TARGET" -c 'sleep 600' >/dev/null 2>&1 || \
  docker run -d --name "$TMP" "$TARGET" >/dev/null

trap 'docker rm -f "$TMP" >/dev/null 2>&1 || true' EXIT

docker exec "$TMP" bash -c '
apt-get update -qq >/dev/null 2>&1 || true
apt-get install -y -qq binutils file >/dev/null 2>&1 || true
echo "路径,AVX指令数"
for f in $(find / -xdev -type f \( -name "*.so" -o -name "*.so.*" -o -name "*.node" \) -size +100k 2>/dev/null); do
  n=$(objdump -d --no-show-raw-insn "$f" 2>/dev/null | grep -c "%ymm" || true)
  [ "${n:-0}" -gt 0 ] && echo "$f,$n"
done | sort -t, -k2 -nr
'
