#!/usr/bin/env bash
# 解析 Linux QQ 官方 deb 下载地址（不含任何分发行为，仅帮助构建脚本取直链）。
# 用法: ./fetch-qq.sh [arch]     # arch: amd64 | arm64
set -euo pipefail
ARCH="${1:-amd64}"

PAGE="https://im.qq.com/qqlinux"
echo "抓取 $PAGE ..."
HTML=$(curl -fsL --retry 3 "$PAGE" || true)
[ -n "$HTML" ] || { echo "页面抓取失败，请手动指定 QQ_DEB_URL"; exit 1; }

# 页面里通常是 dldir1.qq.com 的直链
URL=$(printf '%s' "$HTML" | grep -oE 'https://[^"'"'"']+\.deb' | grep -i "${ARCH}" | head -1 || true)
if [ -z "$URL" ]; then
  URL=$(printf '%s' "$HTML" | grep -oE 'https://dldir1[^"'"'"']+' | head -1 || true)
fi

if [ -z "$URL" ]; then
  echo "未能在页面中解析到 deb 地址。"
  echo "请到 $PAGE 手动复制链接后："
  echo "  QQ_DEB_URL='<直链>' docker build -f docker/Dockerfile.full -t napcat-legacy:1 ."
  exit 1
fi

echo "$URL"
