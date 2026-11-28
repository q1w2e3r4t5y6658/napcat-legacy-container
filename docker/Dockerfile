# 从已有的 NapCat 基础镜像派生，替换掉带 AVX 的 libvips。
# 基础镜像需自备（官方 mlikiowa/napcat-docker 已下架）：
#   docker load -i napcat-base.tar.gz
#   docker tag <image-id> napcat-base:latest
ARG BASE_IMAGE=napcat-base:latest
FROM ${BASE_IMAGE}

ENV DEBIAN_FRONTEND=noninteractive

# 1) 先装 xdg-utils：镜像内 linuxqq 声明了该依赖但没装，会卡住后续所有 apt 操作
RUN set -eux; \
    apt-get update; \
    apt-get install -y --no-install-recommends xdg-utils || apt-get -f install -y; \
    apt-get install -y --no-install-recommends libvips42; \
    rm -rf /var/lib/apt/lists/*

# 2) 把 QQ 自带的 AVX 版 libvips 换成发行版编译的版本（无 AVX，逐条 objdump 验证过）
RUN set -eux; \
    SRC=/opt/QQ/resources/app/sharp-lib/libvips-cpp.so.42; \
    if [ -f "$SRC" ] && [ ! -L "$SRC" ]; then mv "$SRC" "$SRC.orig"; fi; \
    ln -sf /usr/lib/x86_64-linux-gnu/libvips-cpp.so.42 "$SRC"; \
    ls -l "$SRC"
