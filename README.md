# NapCat on legacy x86 (no AVX)

> 让 NapCat + QQ 客户端跑在**缺少 AVX / SSE4.2 的老 CPU** 上的容器方案。
> 适用于 Intel Pentium / Celeron（Sandy Bridge 之前）、Atom、早期 Core 2 等。

在 2010 年代的机器上直接跑 `napcat` 官方镜像，QQ 会在启动瞬间被内核 `SIGILL` 打死：

```
traps: qq[1234] trap invalid opcode ip:7f... sp:... error:0 in libvips-cpp.so.42
```

本仓库给出根因分析与可复现的修复脚本。

---

## 根因

QQ 客户端（Electron）自带一份 `sharp` 用的 `libvips-cpp.so.42`。这份二进制**用 AVX 指令编译，且没有运行时 CPU 派发**（意味着代码里没有 `__builtin_cpu_supports` 这类分支），于是：

- 支持 AVX 的机器：正常
- 不支持 AVX 的老机器：**一执行就 SIGILL**

我们扫描了 QQ 客户端里所有原生库，只有它这一个真正致命，其余都做了 CPU 派发：

| 库 | AVX 指令数 | 会崩吗 |
|---|---|---|
| `libvips-cpp.so.42`（QQ 自带） | 29649 | **会崩**（无 CPU 派发） |
| `libAVSDKPlugin.so` | 214562 | 不会（运行时派发） |
| `libffmpeg.so` | 20001 | 不会 |
| `wrapper.node` | 12317 | 不会 |
| `libcrypto.so.1.1` | 6456 | 不会 |
| `libopenh264.so` | 3254 | 不会 |

所以**只需要替换这一个库**，不需要重编整个 QQ。

换法有两种，任选其一：

1. **用发行版包**（最快）：`apt-get install libvips42`，把 QQ 自带的那个软链过去。
2. **自己编译**（最可控）：用 `-mno-avx -mno-sse4.2` 编一份，见 `scripts/build-libvips.sh`。

两种我们都实测过，`objdump` 检查 AVX 指令数均为 0。

---

## 预编译产物

**只想下一个文件的话**，直接拿这个，覆盖进容器即可：

👉 [`libvips-cpp.so.42`](https://github.com/q1w2e3r4t5y6658/napcat-legacy-container/releases/download/v1.0.0/libvips-cpp.so.42)（348 KB）

```bash
docker cp libvips-cpp.so.42 <容器名>:/opt/QQ/resources/app/sharp-lib/libvips-cpp.so.42
docker restart <容器名>
```

若启动时报缺 `libvips.so.42`（极简镜像才会），再补一个
[`libvips.so.42`](https://github.com/q1w2e3r4t5y6658/napcat-legacy-container/releases/download/v1.0.0/libvips.so.42)：

```bash
docker cp libvips.so.42 <容器名>:/usr/lib/x86_64-linux-gnu/
```

完整的包（含软链接、校验和、说明）也放在 releases 里：

[libvips-8.12.1-noavx-x86_64.tar.gz](https://github.com/q1w2e3r4t5y6658/napcat-legacy-container/releases/download/v1.0.0/libvips-8.12.1-noavx-x86_64.tar.gz)

- 基于 Ubuntu 22.04（glibc 2.35）构建，目标机需有 glib v2 / expat 等运行库
- 仅改编译选项，未改源码；源码为上游 v8.12.1（LGPL-2.1-or-later）

---

### 校验和

| 文件 | SHA256 | MD5 |
|---|---|---|
| `libvips-cpp.so.42` | `0bb711ccb84c705b294d55c82297811b6a80bd9154d42f3a1cbdeac1f438c262` | `d2c9a5185aa7eb651c3cd016f0a749dd` |
| `libvips.so.42` | `f4c6298a3df6558cc59e77a365016826390aaaad55457e1ef5fdca8bf3e925b9` | `e42ea09f196101bb0df5e7737a5f9c8e` |
| `libvips-8.12.1-noavx-x86_64.tar.gz` | `b79b8d70dadedeb3c1de8e82d614ebeadc164264df21034ab942b63546448355` | `1796a6b656ba89030297fcc74ac7064a` |

```bash
sha256sum -c <<'EOF'
0bb711ccb84c705b294d55c82297811b6a80bd9154d42f3a1cbdeac1f438c262  libvips-cpp.so.42
f4c6298a3df6558cc59e77a365016826390aaaad55457e1ef5fdca8bf3e925b9  libvips.so.42
EOF
```

### 相关仓库

- [`qq-legacy-x86`](https://github.com/q1w2e3r4t5y6658/qq-legacy-x86) —— 只针对 QQ 客户端本身的修复，
  包含打好补丁的 deb、单文件替换脚本与 AVX 实测数据。不涉及 NapCat。

---

## 完整自建（全量复现，不依赖任何现成镜像）

`docker/Dockerfile.full` 从 `ubuntu:22.04` 开始，把 QQ 客户端、Xvfb、libvips 修复、
NapCat 产物全部装好，**仓库本身不分发任何腾讯二进制**——QQ 在构建时从官方渠道下载。

```bash
# 1) 取官方 deb 直链（或自己从 https://im.qq.com/qqlinux 复制）
QQ_DEB_URL=$(scripts/fetch-qq.sh amd64)

# 2) 先构建 NapCat 产物
scripts/build-napcat.sh v4.18.42        # 产出 work/dist
cp -a work/dist dist-napcat

# 3) 构建镜像
docker build -f docker/Dockerfile.full \
  --build-arg QQ_DEB_URL="$QQ_DEB_URL" \
  -t napcat-legacy:1 .
```

这样做的好处：**版本可追溯、不夹带二进制、不怕上游删库**。缺点是要自己跑一次构建。

> 为什么不在 release 里直接放完整镜像 tar？
> 那里面是腾讯的 QQ 客户端二进制，属于再分发，和“任何人都能下载解包”是两回事——
> 构建时下载则完全没有这个问题，效果一样。

---

## 快速开始

### 方案 A：从已有的 NapCat 镜像派生（最简单）

```bash
# 前提：本机已有一个能跑的 napcat 基础镜像（例如旧版 mlikiowa/napcat-docker:latest，
# 该镜像已从 Docker Hub 下架，需要自备 tar 后 docker load）
cd docker
docker build -t napcat-legacy:1 -f Dockerfile .
```

### 方案 B：自己编 libvips 再替换（不依赖发行版包）

```bash
scripts/build-libvips.sh          # 编译到 ./out/vips
scripts/build-image-from-vips.sh  # 打成镜像（见脚本内注释）
```

### 运行

```bash
cd compose
cp .env.example .env   # 按需修改
docker compose up -d
```

首次启动需要扫码登录，二维码在容器日志里，也会存到 `/app/napcat/cache/qrcode.png`。

---

## 常见坑

| 现象 | 原因 | 处理 |
|---|---|---|
| 启动即 `SIGILL` | QQ 自带 AVX版 libvips | 本文的替换方案 |
| `apt` 装任何包都失败：`linuxqq : Depends: xdg-utils` | 官方镜像里 linuxqq 依赖没满足 | 先单独 `apt-get install xdg-utils` |
| 构建镜像 401 / buildkit 报错 | 部分 NAS 镜像源不支持 buildkit HEAD | `DOCKER_BUILDKIT=0 docker build ...` |
| 拉 dump: `registry-1.docker.io` 超时 | 网络 | 用镜像前缀，例如 `docker.m.daocloud.io/` |
| 重启后可能要求重新扫码 | QQ 本地快速登录态失效 | 属客户端行为，通常无法完全避免 |
| 插件市场进不去 | 索引仓库已删除 + raw.githubusercontent 不通 | 见 `scripts/patch-plugin-index.sh` |

更多见 [`docs/pitfalls.md`](docs/pitfalls.md)。

---

## 从源码构建 NapCat 本体

上游仓库已于 2026-11 清空，但社区保留的完整镜像仍可按 tag 检出：

```bash
scripts/build-napcat.sh v4.18.42
```

脚本里处理了两个坑：

1. **WebUI 构建会 SIGILL**：`vite-plugin-image-optimizer` 依赖的 `sharp` 自带 AVX 版 libvips——和 QQ 那个是同一个病。脚本用环境变量跳过图片优化步骤。
2. **版本号会变成 `1.0.0-dev`**：版本插件要去 GitHub API 查 tag，仓库没了就回退。脚本用 `NAPCAT_VERSION` 显式指定。

---

## 目录

```
docker/     Dockerfile 与构建脚本
scripts/    libvips 编译、NapCat 源码构建、AVX 扫描、插件索引补丁
compose/    基础运行 compose 示例
docs/       踩坑记录与 AVX 实测数据
```

## 许可

脚本与文档：MIT。
NapCat 本体、QQ 客户端等第三方组件**不在本仓库内**，其许可与分发限制请遵守各自协议。
