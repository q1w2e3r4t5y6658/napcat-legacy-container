# 踩坑记录

按遇到的顺序整理，都是实测出来的。

## 1. 启动即 SIGILL

```
traps: qq[152] trap invalid opcode ip:7f... in libvips-cpp.so.42
```

QQ 自带的 libvips 用 AVX 编译且无运行时派发。解决：换成发行版包或自编译版本。
见 `scripts/build-libvips.sh` 与 `docs/avx-matrix.md`。

## 2. apt 装任何包都失败

```
linuxqq : Depends: xdg-utils but it is not going to be installed
```

官方镜像里 linuxqq 的依赖没被满足，dpkg 会把整个 apt 事务挡住。
先单独装 `xdg-utils`，再装其它包。

## 3. docker build 报 401

部分 NAS 的镜像源不支持 buildkit 的探测请求。加 `DOCKER_BUILDKIT=0`。

## 4. 拉基础镜像超时

`registry-1.docker.io` 直连常超时，用镜像前缀（如 `docker.m.daocloud.io/`）拉取后重新 tag。

## 5. 构建 NapCat 源码时 WebUI 编译 SIGILL

```
✓ 3317 modules transformed.
rendering chunks...
Illegal instruction (core dumped)
```

`vite-plugin-image-optimizer` 依赖 `sharp`，而 `sharp` 的 npm 包自带**同一份 AVX 版 libvips** ——
和 QQ 里那个是同一个病。

绕过：给 `vite.config.ts` 加开关，构建时跳过图片优化：

```ts
...(process.env.NAPCAT_SKIP_IMGOPT ? [] : [ViteImageOptimizer({})]),
```

注意这会导致构建产物的图片未压缩（体积略大），不影响功能。

## 6. 构建出来的版本号是 1.0.0-dev

版本插件会请求 GitHub API 拿最新 tag。仓库被删后请求失败，回退成 `1.0.0-dev`。
构建时显式传 `NAPCAT_VERSION=4.18.42`。

## 7. 每次重启都要重新扫码

QQ 的本地快速登录态在容器重建后失效（错误码 `140022010`）。密码回退又会要求短信验证。

根因不止一个，**MAC 地址随机变化**是其中最隐蔽的一个：Docker 每次创建容器都会随机分配 MAC，
而 QQ 把 MAC 算进设备标识，于是“同一台机器”在 QQ 眼里每次都是新设备。

固定以下五项后明显改善（但仍不能保证 100% 免扫码）：

- `--mac-address`
- `--network <net> --ip <addr>`
- `--hostname`
- 把宿主机文件只读挂到 `/etc/machine-id`
- 把 `/app/.config/QQ` 持久化挂载

## 8. 机器人"活着但不回消息"

典型特征：

- 容器 `Up`，OneBot HTTP 接口能查 `get_login_info`、`get_group_list`
- 但群消息一条都进不来，日志里没有任何 `接收` 记录
- 发送消息返回 `EventChecker Failed ... {"result":1006514,"errMsg":"网络连接异常!"}`

这是 **QQ 客户端与服务器的长连接断了**，不是容器网络问题（容器内 curl 外网正常）。
NapCat 依赖的回调监听器（`NodeIKernelMsgListener`）同时用于收消息和发消息回执，所以两端一起失效。

处理：只能重启容器并重新登录。属于这套 hook 方案的上游限制，不是配置问题。

## 9. 断线重连后机器人对旧消息刷屏

QQ 会补推积压消息，AstrBot 之类框架会逐条处理并回复十几分钟前的消息。
需要在框架侧按消息时间戳过滤（丢弃超过 N 秒的旧消息），或调低其限流策略。

## 10. 插件市场打不开

NapCat 插件市场的索引来自 `NapNeko/napcat-plugin-index`，该仓库已随主仓库删除；
同时 `raw.githubusercontent.com` 在部分网络下不可达。

社区保留了归档索引，且部分 GitHub 加速前缀可以正常返回 JSON。
用 `scripts/patch-plugin-index.sh` 修改索引地址与镜像前缀即可（需重启 NapCat）。
