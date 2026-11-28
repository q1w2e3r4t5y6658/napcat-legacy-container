#!/usr/bin/env bash
# NapCat 插件市场的索引仓库随主仓库一起被删除，且 raw.githubusercontent.com
# 在部分网络下不可达。此脚本把索引指向社区归档仓库，并注入一个可用的镜像前缀。
#
# 用法: ./patch-plugin-index.sh <容器名> [社区仓库] [镜像前缀]
# 例:   ./patch-plugin-index.sh napcat HolyFoxTeam/napcat-plugin-community-index https://ghfast.top/
set -euo pipefail

CONTAINER="${1:?usage: patch-plugin-index.sh <container> [repo] [mirror]}"
COMMUNITY_REPO="${2:-HolyFoxTeam/napcat-plugin-community-index}"
MIRROR="${3:-https://ghfast.top/}"
DEAD_REPO="NapNeko/napcat-plugin-index"

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

docker cp "$CONTAINER":/app/napcat/napcat.mjs "$TMP/napcat.mjs"
cp "$TMP/napcat.mjs" "$TMP/napcat.mjs.bak"

python3 - "$TMP/napcat.mjs" "$DEAD_REPO" "$COMMUNITY_REPO" "$MIRROR" <<'PY'
import sys
path, dead, community, mirror = sys.argv[1:5]
s = open(path, encoding="utf-8", errors="ignore").read()

if dead in s:
    s = s.replace(dead, community)
    print("index repo ->", community)
else:
    print("warn: 未找到原索引仓库字符串，可能已打过补丁")

prefix = mirror.rstrip("/") + "/https://raw.githubusercontent.com"
if prefix not in s:
    anchor = '"https://raw.githubusercontent.com",'
    if anchor in s:
        s = s.replace(anchor, anchor + '\n  "%s",' % prefix, 1)
        print("mirror added:", prefix)
    else:
        print("warn: 未找到镜像列表锚点")
else:
    print("mirror already present")

open(path, "w", encoding="utf-8").write(s)
PY

docker cp "$TMP/napcat.mjs" "$CONTAINER":/app/napcat/napcat.mjs
echo "已写入容器。需要 docker restart ${CONTAINER} 才能生效（会要求重新扫码）。"
