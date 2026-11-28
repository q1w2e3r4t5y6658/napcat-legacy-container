# AVX 实测数据

在一台 **Intel Pentium P6100（2010，2 核 2.0GHz，支持 SSE2/SSSE3，不支持 SSE4.1/4.2/AVX/AVX2）** 的机器上，
对一个 QQ NT Linux 客户端（`/opt/QQ`）里的全部原生库做了反汇编统计。

统计方法：

```bash
for f in $(find /opt/QQ -type f \( -name '*.so*' -o -name '*.node' \) -size +100k); do
  n=$(objdump -d --no-show-raw-insn "$f" | grep -c '%ymm')
  [ "$n" -gt 0 ] && echo "$n $f"
done
```

结果：

| 文件 | AVX 指令数 | 是否致命 |
|---|---|---|
| `resources/app/sharp-lib/libvips-cpp.so.42` | 29649 | **致命**（无运行时 CPU 派发，直接 SIGILL） |
| `resources/app/avsdk/libAVSDKPlugin.so` | 214562 | 不致命（CPUID 派发） |
| `libffmpeg.so` | 20001 | 不致命 |
| `resources/app/wrapper.node` | 12317 | 不致命 |
| `resources/app/avsdk/libcrypto.so.1.1` | 6456 | 不致命 |
| `resources/app/avsdk/libopenh264.so` | 3254 | 不致命 |
| `resources/app/libparent-ipc-core-x64.so` | 382 | 不致命 |
| `resources/app/iohook.node` | 105 | 不致命 |
| `resources/app/initIpc_x64.node` | 128 | 不致命 |
| `resources/app/initIpc_ia32.node` | 27 | 不致命 |

## 结论

"库里有 AVX 指令" 不等于 "会在老 CPU 上崩"。**是否致命取决于有没有运行时 CPU 派发**：
ffmpeg / openssl / h264 这类成熟库会在启动时探测 CPU 能力，老机器自动走 SSE2 路径；
而 QQ 自带的这份 libvips 是直接按 AVX 编译的，没有回退路径。

因此**只需要替换 libvips 一个文件**，不需要重编 QQ 本体。

## 替换后的验证

发行版 `libvips42` 与我们用 `-mno-avx` 自编译的版本，`objdump | grep -c '%ymm'` 均为 **0**：

```
libvips-cpp.so.42      AVX=0
libvips.so.42          AVX=0
```
