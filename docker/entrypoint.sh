#!/usr/bin/env bash
# 无头启动：Xvfb -> QQ 客户端 -> NapCat 注入
set -euo pipefail

export DISPLAY=":1"
Xvfb :1 -screen 0 1080x760x16 +extension GLX +render >/tmp/xvfb.log 2>&1 &
sleep 2

# NapCat 通过预加载注入到 QQ 进程（具体参数以其文档为准）
export NAPCAT_GID="${NAPCAT_GID:-0}"
export NAPCAT_UID="${NAPCAT_UID:-0}"

exec /opt/QQ/qq --no-sandbox
