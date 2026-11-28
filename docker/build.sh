#!/usr/bin/env bash
# 构建打补丁后的镜像。基础镜像名可用 BASE_IMAGE 覆盖。
set -euo pipefail
cd "$(dirname "$0")"
BASE_IMAGE="${BASE_IMAGE:-napcat-base:latest}"
TAG="${TAG:-napcat-legacy:1}"

# 部分 NAS/镜像源不支持 buildkit 的 HEAD 探测，会返回 401，这里强制关掉
DOCKER_BUILDKIT=0 docker build \
  --build-arg "BASE_IMAGE=${BASE_IMAGE}" \
  -t "${TAG}" \
  -f Dockerfile .

echo "built: ${TAG}"
