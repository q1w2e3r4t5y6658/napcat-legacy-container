#!/usr/bin/env bash
# 从源码构建 NapCat（生成 napcat.mjs 与静态资源）。
# 上游仓库已被清空，默认用社区保留的完整镜像仓库，可自行替换 REPO。
#
# 用法: ./build-napcat.sh [tag] 
set -euo pipefail

TAG="${1:-v4.18.42}"
REPO="${REPO:-kizunerwe/NapCatQQ}"          # 含 v4.18.42 完整历史的镜像仓库
PROXY="${PROXY:-https://ghfast.top/}"        # GitHub 加速前缀，留空则直连
WORK="${WORK:-$(pwd)/work}"
BUILDER="${BUILDER:-napcat-builder}"
NODE_IMAGE="${NODE_IMAGE:-node:24-bookworm-slim}"

mkdir -p "$WORK"
cd "$WORK"

if [ ! -d src ]; then
  URL="${PROXY}https://github.com/${REPO}/archive/refs/tags/${TAG}.tar.gz"
  echo "downloading ${URL}"
  curl -fL --retry 3 -o src.tar.gz "$URL"
  mkdir -p src && tar xzf src.tar.gz -C src --strip-components=1
fi

docker rm -f "$BUILDER" >/dev/null 2>&1 || true
docker run -d --name "$BUILDER" -v "${WORK}/src:/src" -w /src "$NODE_IMAGE" sleep infinity >/dev/null

docker exec "$BUILDER" bash -c '
set -euo pipefail
apt-get update -qq
apt-get install -y -qq python3 make g++ >/dev/null
npm i -g pnpm@9 --registry=https://registry.npmmirror.com >/dev/null 2>&1
'

docker exec -e PYTHON=/usr/bin/python3 "$BUILDER" bash -c '
set -euo pipefail
cd /src
pnpm config set registry https://registry.npmmirror.com >/dev/null
pnpm install --frozen-lockfile
'

# 坑 1：WebUI 构建时 vite-plugin-image-optimizer -> sharp 自带 AVX 版 libvips，
# 在老 CPU 上直接 SIGILL。给配置加一个开关，构建时跳过图片优化。
docker exec "$BUILDER" bash -c '
cd /src/packages/napcat-webui-frontend
python3 - <<PY
p="vite.config.ts"
s=open(p).read()
old="      ViteImageOptimizer({}),"
new="      ...(process.env.NAPCAT_SKIP_IMGOPT ? [] : [ViteImageOptimizer({})]),"
if old in s:
    open(p,"w").write(s.replace(old,new))
    print("patched vite.config.ts")
else:
    print("already patched or pattern changed")
PY
'

# 坑 2：版本插件会去已删除的 GitHub API 查 tag，失败就回退成 1.0.0-dev，
# 所以必须显式给 NAPCAT_VERSION。
docker exec -e NAPCAT_SKIP_IMGOPT=1 -e NAPCAT_VERSION="${TAG#v}" "$BUILDER" bash -c '
set -euo pipefail
cd /src && pnpm build:webui
cd /src && pnpm build:shell
'

OUT="${WORK}/dist"
rm -rf "$OUT" && mkdir -p "$OUT"
docker cp "$BUILDER":/src/packages/napcat-shell/dist/. "$OUT"/
docker rm -f "$BUILDER" >/dev/null

echo "done -> ${OUT}"
echo "提示：napcat.mjs 需要 express/ws 等运行时依赖，需连同 node_modules 一起放入 /app/napcat。"
