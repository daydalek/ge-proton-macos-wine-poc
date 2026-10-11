# GE-Proton 11 多媒体补丁移植到 macOS Wine

研究日期：2026-10-11。目标：独立 Wine 构建、独立依赖目录、独立测试 prefix，覆盖 Apple Silicon 上的 x86/x64 Windows 游戏。全部下载、源码调整和探针产物保存在当前项目中，现有 CrossOver 和系统 Wine 保持原状。

## 判断与验证边界

**已完成独立 macOS PoC 的编译和安装：x86-64 宿主 Wine + Rosetta + 新 WoW64，包含 i386/x86_64 Windows 模块。本机双位宽 DirectShow 样片已通过运行测试和用户画面、声音反馈；实际游戏效果保留独立验收范围。**

GE-Proton 11-7 指定的 Valve Wine，加一个前置补丁和两处上下文调整后，64 个视频补丁全部应用成功。macOS 宿主调整涉及 10 个文件，补丁在独立准备的完整源码上再次复现。上游 Wine 11.0 与移植版均已完成编译和安装；补丁应用、链接、解码和画面呈现各自记录证据。

当前交付采用锁定的 Valve Wine 树和 GE 多媒体系列，并保留上游 Wine 11.0 作基础启动与 PCM 音频回归对照。原版的 GStreamer 后端在本次局部依赖配置中省略，压缩视频的 A/B 范围受此限制；两版源分支也包含其他差异。

## 1. 已检查的源码

| 项目 | 固定版本 | 用途 |
|---|---|---|
| GE-Proton | 11-7，commit `c191f35dcebbeccfacd3b4c6f6eea026e588c1c2` | 检查已发布的 GE 11 补丁和构建顺序 |
| Valve Wine | `46b29104e3741fe23bf5e2547196a253aab88c89` | GE 11-7 的 Wine submodule 基底 |
| FFmpeg | `9047fa1b084f76b1b4d065af2d743df1b40dfb56` | GE 固定的 FFmpeg submodule |
| 上游 Wine | `wine-11.0` | 适用性对照、macOS/WoW64 配置探针 |

GE 的 annotated tag 对象为 `4d2eb7396b175821d2a4beed97e3d36da3012bde`，解引用后得到上述 commit。归档 SHA-256 保存在 [source-lock.json](poc-kit/source-lock.json)。选择 11-7 是为了覆盖 GE 11 初版视频重构之后的修复。

来源：[GE 11-7 发布](https://github.com/GloriousEggroll/proton-ge-custom/releases/tag/GE-Proton11-7)、[固定 GE 源码](https://github.com/GloriousEggroll/proton-ge-custom/tree/c191f35dcebbeccfacd3b4c6f6eea026e588c1c2)、[固定 Valve Wine](https://github.com/ValveSoftware/wine/tree/46b29104e3741fe23bf5e2547196a253aab88c89)。

## 2. 补丁结构与实际依赖

GE 11-7 的 `patches/ge-video-rework/` 根目录包含 **64 个 `.patch` 文件**，编号到 0062，其中 0009、0022 各有两个文件。构建脚本按文件名 glob 顺序应用；`disabled/` 子目录独立保存停用文件。

| 补丁组 | 实际作用 | macOS 移植关注点 |
|---|---|---|
| 0001 | 将 parser、decoder、MF glue、WM reader 和 media-converter 整合进 winedmo，移除 winegstreamer 构建/注册 | 共 56 个文件，12,743 行增加、13,392 行删除；承担主体改动 |
| 0002–0003 | SourceReader、媒体会话、EVR、MediaEngine、buffer、工作队列 | WMV/DirectShow 路径与 MF 内部接口存在交叉依赖 |
| 0004 | Quartz、QASF、WMVCore、DirectDraw、VMR7/9、AMStream、传统 codec wrapper | 2035 行；应连同前置接口和注册变化审核 |
| 0005–0007 | 音频、DirectSound/DirectMusic、prefix 注册和运行时支撑 | PulseAudio 部分对应 Linux；macOS 使用 CoreAudio |
| 0008–0027 | 游戏行为修复、ASF stream selection、drain、allocator、格式切换、画面方向 | 本地 WMV/ASF 测试重点 |
| 0028–0062 | 网络媒体、MediaEngine、alpha、H.264、replay/completion、Quartz colour、compressed ASF | 按目标 API 确定移植范围及依赖闭包 |

实际顺序测试发现：

1. 直接对 GE 锁定的 Valve Wine 应用 0001，唯一冲突位于待删除的 `dlls/winegstreamer/unixlib.c`。先应用 GE 的 `wine-wayland/0134-winegstreamer-Don-t-force-x11-display-type.patch`，0001–0005 全部通过。这个前置改动改变了待删除文件的上下文。
2. 0006 的 `loader/wine.inf.in` hunk 依赖额外的注册列表上下文。实验先应用其余文件，再将唯一的 `11,,winegstreamer.dll,1` 改成 `11,,winedmo.dll,1`。
3. Valve Wine 源码归档省略生成文件 `configure`；0011 同时修改 `configure.ac` 和生成的 `configure`。实验应用源文件部分，后续构建阶段重新生成 `configure`。
4. 经过这两处记录在案的调整，剩余视频补丁全部顺序应用成功。日志见 [sequence-check.json](poc-kit/sequence-check.json)、[后续日志](poc-kit/sequence-check-cont.json)。

上游 Wine 11.0 的直接适用性检查显示多处冲突和缺失文件：包括 Proton media-converter、winedmo 的父目录源文件配置、传统 codec 模块和接口差异。[完整检查结果](poc-kit/patch-check.json) 保留原始错误。

这组补丁包含 Proton 的 media-converter 数据库和 Unix 回调接口。移植到上游时，需要对 `winedmo`、`include/wine/winedmo.h`、COM class/IDL、WMVCore、QASF 和注册模板建立同一版本的接口闭包。先从完整参考树确认行为，再缩小模块范围。

来源：[补丁顺序脚本](https://github.com/GloriousEggroll/proton-ge-custom/blob/c191f35dcebbeccfacd3b4c6f6eea026e588c1c2/patches/protonprep-valve-staging.sh)、[视频补丁目录](https://github.com/GloriousEggroll/proton-ge-custom/tree/c191f35dcebbeccfacd3b4c6f6eea026e588c1c2/patches/ge-video-rework)。

## 3. FFmpeg 与呈现路径

移植后的 `dlls/winedmo/Makefile.in` 使用 `FFMPEG_LIBS`，额外链接 `-lswscale -lswresample`。Unix 侧 `unix_private.h` 引入 libavutil、libavformat、libavcodec、libswscale、libswresample。对推荐的 x86-64 Mach-O Wine，以上动态库全部需要 x86-64 slice；Windows PE DLL 分别构建 i386/x86_64。

GE 的 Proton Makefile 为 FFmpeg 设置 `--target-os=linux` 和 Linux cross-prefix。macOS 需要独立的 Darwin FFmpeg 构建配方：先采用软件解码，显式开启 ASF、WMV1/2/3、VC-1、WMA、MPEG-1/2 所需的 demuxer/decoder/parser；同时保留 PCM、scale/resample 和所需 bitstream filters。每个样本通过 `ffprobe` 记录 codec、容器、分辨率、音轨和帧率。

**必须优先使用 GE 指定的 FFmpeg commit。** `pcm_byte_order_reverse_bsf.c` 和 `unix_private.h` 复刻了 FFmpeg 私有 `FFBSFContext`、`FFBitStreamFilter` 布局。已对照固定 FFmpeg 的 `bsf.c`、`bsf_internal.h`，字段结构一致。任意替换 FFmpeg 版本都需要重新审计这一 ABI 假设。

Wine Unix 调用表同时包含 `__wine_unix_call_funcs` 和 `__wine_unix_call_wow64_funcs`，以及 demuxer 的 32 位指针转换。它提供了新 WoW64 所需的源码路径；32 位播放和指针/内存生命周期仍需运行测试。

呈现端仍经过 Quartz/VMR/DirectDraw/WineD3D 和 macOS 驱动。核心风险集中在 RGB/NV12 协商、stride、上下方向、allocator 生命周期、窗口表面和播放完成/跳过处理。每个样本均应分别记录解码帧数、renderer 接收状态和实际窗口画面。

来源：[GE Makefile](https://github.com/GloriousEggroll/proton-ge-custom/blob/c191f35dcebbeccfacd3b4c6f6eea026e588c1c2/Makefile.in)、[固定 FFmpeg bsf.c](https://github.com/FFmpeg/FFmpeg/blob/9047fa1b084f76b1b4d065af2d743df1b40dfb56/libavcodec/bsf.c)、[bsf_internal.h](https://github.com/FFmpeg/FFmpeg/blob/9047fa1b084f76b1b4d065af2d743df1b40dfb56/libavcodec/bsf_internal.h)。

## 4. Apple Silicon 构建路线

推荐路径：

```text
Apple Silicon / macOS
  → Rosetta 执行 x86-64 Mach-O Wine 与 wineserver
  → x86-64 Unix 依赖、winemac.drv、CoreAudio
  → i386 + x86_64 Windows PE 模块 / 新 WoW64
  → x86 或 x64 Windows 游戏
```

新 WoW64 将 32 位 Windows 调用桥接到 64 位 Unix 侧，macOS 构建侧使用 64 位宿主库。Wine 11.0 发布说明将新 WoW64 列为 fully supported，并采用统一 `wine` loader。对独立新 prefix 使用默认的 64 位初始化，分别通过 x86/x64 EXE 验证两个执行路径。

ARM64/ARM64EC 原生 Wine 加 x86 仿真应作为后续独立项目。Wine 10.0 的官方说明提供外部 x86-64 仿真接口；macOS 上的具体仿真库、加载机制和图形运行路径需要独立验证。当前 PoC 优先使用已验证可执行的 Rosetta 宿主路径。

2026-10-11 初始环境探测记录（后续工具准备见第 8 节）：

| 检查 | 结果 |
|---|---|
| 系统 | arm64，macOS 27.2，Xcode-beta 开发目录 |
| Rosetta | `arch -x86_64 /usr/bin/true` 成功；自编 x86-64 Mach-O 小程序成功执行 |
| Windows 交叉编译 | 本机 LLVM 22.1.8 成功生成 x86、x64 COFF 目标文件 |
| Windows PE 链接 | `-fuse-ld=lld` 探针失败：当前工具路径缺少链接器 |
| Wine configure | x86-64 宿主 C/C++ 编译器检查通过；停在 Bison 版本检查，要求 3.0+ |
| 多媒体依赖 | 当前探测到的 Homebrew 依赖以 ARM 安装为主；PoC 需独立准备 x86-64 FFmpeg/FreeType 等依赖 |

该表记录工具补齐前的状态；初始失败证据保存在 [configure 探针日志](poc-kit/configure-probe.log)。2026-10-12 的实际构建使用局部 LLVM-mingw、Bison、Autoconf、FFmpeg 和 FreeType，最新配方及结果见第 8 节。

来源：[Wine 11.0 发布说明](https://github.com/wine-mirror/wine/blob/wine-11.0/ANNOUNCE.md)、[Wine 11.0 configure.ac](https://github.com/wine-mirror/wine/blob/wine-11.0/configure.ac)、[Wine 10.0 ARM64 仿真接口说明](https://list.winehq.org/hyperkitty/list/wine-announce%40list.winehq.org/thread/JN2HC7JA7DUGMRJBAD7RPYLE65K3MAFQ/)。

## 5. 隔离构建流程

目录约定：当前项目的 `work/poc/{src,build,stage,prefixes,logs,fixtures,tools}`。`stage/baseline` 与 `stage/media` 保存两个独立安装；`prefixes/baseline` 与 `prefixes/media` 分别初始化。

### 阶段 A：可复现源码准备

```bash
python3 outputs/poc-kit/prepare.py
```

脚本校验已有源码归档的 SHA-256；新目录使用 `work/repro`，已有目录触发退出。脚本只执行源码准备、补丁适用性检查和有记录的两处调整。已在本机独立复现此流程。输出 `application-log.json` 保留全部 65 次应用（1 个前置补丁 + 64 个视频补丁）。

### 阶段 B：工具与宿主依赖

1. 在 `work/poc/tools` 准备 Bison 3+、Autoconf、支持 Windows PE 的 Clang/LLD 工具链、必要的资源编译工具；记录版本和来源。Wine 的 bundled PE 库应跟随对应源码构建。
2. 把锁定 FFmpeg 构建到 `work/poc/stage/deps-x64`。以 Darwin/x86-64、shared libs、局部 install prefix 配置；核对五个 libav/sw 动态库的架构和安装名。
3. 把 FreeType 及其所需依赖同样构建为 x86-64。字体和 Cocoa/CoreAudio 是基线验收的一部分。`PKG_CONFIG_LIBDIR` 显式限定到局部依赖目录。
4. 对 PE 工具链先执行 x86/x64 COFF + PE 链接探针，再执行 Wine 的 configure。宿主工具可使用 ARM64 可执行文件，输出架构由编译目标控制。

最新构建配方封装在项目内，全部写入局部目录：

```bash
bash outputs/poc-kit/build-deps.sh
bash outputs/poc-kit/build-wine.sh baseline
bash outputs/poc-kit/build-wine.sh media
bash outputs/poc-kit/build-probes.sh
bash outputs/poc-kit/generate-samples.sh
python3 outputs/poc-kit/package.py
python3 outputs/poc-kit/static-check.py
```

源码准备默认使用新的 `work/repro`；已有交付包需要先另存，打包脚本会保护已有 `outputs/wine-poc`。配方固定 FFmpeg、FreeType 与工具版本，自动生成配置头、请求代码和 Vulkan 头，并应用 `macos-platform.patch`。当前 macOS 配方停用 `amd_ags_x64` 和额外 `loader64`；统一 `wine` 入口使用本机 SDK 的 Mach-O 地址预留机制。运行时最低系统版本为 macOS 27.0。

### 阶段 C：用户命令行验收

交付包路径为 `outputs/wine-poc`：

```bash
bash outputs/wine-poc/probe.sh media x86 play wmv2 default
bash outputs/wine-poc/probe.sh media x64 play wmv2 vmr7
bash outputs/wine-poc/probe.sh media x86 reader wmv2
bash outputs/wine-poc/run.sh media '/绝对路径/游戏副本/game.exe'
```

脚本使用包内 Wine/wineserver、每版独立 prefix、缓存和日志，将工作目录设为 EXE 所在目录，并停用自动宿主菜单快捷方式生成。详细命令及停止实验服务的方法见 `wine-poc/README.md`。用户随后授权代理运行样片并提供反馈选项；代理核对进程、日志和播放事件，用户确认画面与声音。

对游戏使用副本。独立 prefix 负责 Wine 状态隔离，Wine 的 Z: 映射可访问宿主文件。

## 6. 验收矩阵与定位方法

| 层级 | 测试 | 通过标准 |
|---|---|---|
| 基线启动 | 原版 x64 EXE、原版 x86 EXE、wineboot、窗口和声音 | 两种位宽均完成启动；日志确认自建 Wine 与对应 PE 模块 |
| 解码 | WMV1/2/3、VC-1+WMA、MPEG-1，必要时 H.264/AVI | 记录 codec、解码帧、时间戳和输出格式 |
| API | DirectShow RenderFile、QASF/WMVCore、AMStream/DirectDraw | 明确实际调用 API 和 filter graph，分别测试对应入口 |
| 呈现 | 默认 renderer、VMR7、VMR9、窗口/全屏 | 可见连续画面，颜色/方向正确，声音同步 |
| 生命周期 | 自然播放结束、跳过、seek、重复播放、关窗 | 游戏继续运行，线程和 allocator 正常释放 |
| 回归 | baseline 已正常工作的样本；纯音频和普通窗口 | 原有可用行为继续通过 |

每个样本记录：SHA-256、EXE 位宽、容器/codec、入口、源码提交、构建配置、prefix、工作目录、graph/filter、DLL 加载日志、画面截图或录屏、音频状态、退出状态。优先使用授权的游戏资源或自行生成样本。

定位顺序：COM 创建/注册 → demuxer → decoder → output media type → allocator/stride → VMR/DirectDraw → macOS 表面 → drain/completion。声音播放且帧已到 renderer 时，应继续检查呈现和表面路径。DirectShow 与 Media Foundation 样本分别验收；一条 API 的成功只证明该条路径。

扩展验收时可启用 Wine 自带测试套件，运行 Quartz、QASF、WMVCore、MFReadWrite、MF/EVR 的相关测试，重点检查本系列新添的 filesource、mpegvideo、asfreader、colour、MF replay/transform 测试。测试二进制实际路径以构建输出为准。完整日志模式用于故障复现，正常播放测量使用较低日志量以减少时序扰动。

## 7. 实施状态与用户验收

1. 已完成局部工具和依赖准备、两套 Wine 的编译与安装、双位宽探针编译和样本生成。
2. 已保留 GE 补丁顺序、平台最小调整及对应构建失败证据，并复现完整源码准备和平台补丁应用。
3. 用户按第 6 节记录 WMV/ASF、WMVCore、VMR7/9、MPEG-1、PCM 和实际游戏的运行结果。
4. 后续模块收敛与同基底对照构建依据用户的游戏 API 和运行日志开展。PulseAudio、网络 HLS/MediaEngine 和 Vulkan 有各自依赖与测试范围。

本机运行验证覆盖双位宽 WMV2/WMA v2、MPEG-1/MP2 的默认 VMR7 和 WMV2 的显式 GDI。用户已反馈动态画面、声音正常；实际游戏、VMR9 和 Media Foundation 保留各自的验收范围。

## 8. 实施记录（2026-10-12）

当前实施采用锁定的 Valve Wine + GE 64 个补丁。宿主编译中识别并调整 Linux 专用 malloc、futex、NTSync 和 TEB 初始化代码，EGL 条件调用、Vulkan 日志线程编号、media-converter 的 pthread 头文件，Linux CPU 拓扑覆盖，以及一处间接跳转语法；完整 diff 见 `poc-kit/macos-platform.patch`，实际失败日志保存在工作目录。macOS 配方停用依赖 DRM 的 AMD AGS 模块，并补齐 Vulkan XML 生成步骤。

重建以 `poc-kit/build-deps.sh` 和 `poc-kit/build-wine.sh` 为最新配方，覆盖本文早期配置探针及示意命令。运行以交付包 `wine-poc/README.md` 为准。原版构建省略 GStreamer，压缩媒体 A/B 范围受此限制；补丁版 PCM 已完成双位宽验证；基线 PCM 的 Wave Parser 同样依赖 GStreamer，需启用依赖后进行 A/B。

最终交付：`wine-poc/` 保存两套安装、87 个已检查签名与依赖路径的 Mach-O 文件、3174 个已检查 PE 头/架构/节边界的 Wine Windows 模块，以及双位宽探针和 WMV2、MPEG-1、PCM 样本。静态结果见 `wine-poc/static-check.json` 和 `wine-poc/packaging-audit.json`。运行证据见 `wine-poc/playback-test-results.json`，画面与声音采用用户实时反馈。

`wine-poc-rebuild.tar` 保存 9 个锁定的源码/工具归档、Vulkan XML 缓存与最新构建配方。平台补丁的独立源码复现证据见 `poc-kit/platform-patch-check.json`；构建环境及最终日志摘要见 `wine-poc/build-configuration.json`。现有 CrossOver、系统 Wine 和原游戏目录保持原状。


## 8. 本机播放修复与验证（2026-10-12）

FFmpeg 的 WMA 解码器配置改为实际组件名 `wmav1`、`wmav2`。默认 VMR7 的 macOS 呈现路径改为系统内存表面和窗口 DC；软件 DirectDraw 请求启用 NO3D，消除本机 32 位 OpenGL 能力检测崩溃。修改范围为 `dlls/quartz/vmr7_presenter.c`、`dlls/ddraw/main.c`，补丁保存在 `poc-kit/macos-vmr7-window.patch`，重建脚本自动应用。

32 位、64 位默认 WMV2/WMA v2 和 MPEG-1/MP2 样片已由用户确认动态画面、音频正常。日志记录完整播放事件 `EC_COMPLETE`、成功 `Stop` 和退出码 0。显式 GDI 同样已通过双位宽验证。提前停止与静态检查证据见交付包 JSON；实际游戏、VMR9、Media Foundation 继续按第 6 节独立验证。

补丁在 GE 媒体补丁后的原始文件上通过应用检查，生成源码与已编译源码逐字节一致。四个 Quartz/DirectDraw PE 模块的摘要和构建日志记录在 `vmr7-fix-build-configuration.json`。本次使用项目内 Wine 和隔离 prefix。


## 9. 扩展验证

VMR9 WMV2、补丁版 PCM 与 WMVCore reader 已完成双位宽验证，详见 `playback-test-results.json`。测试发现并修复 WoW64 demuxer 销毁桥接的参数结构类型错误；修改 `dlls/winedmo/unixlib.c` 一行，双位宽 reader 复测正常释放。基线 PCM 因省略 GStreamer 而返回 0x80040218，记录为当前配置限制。实际游戏由用户测试，Media Foundation API 保留独立验证范围。


## 10. 实际游戏验证：《春天的足音》

原始入口 `haruoto.exe` 在副本和独立 prefix 中经用户确认 OP 画面完整、对齐、音频正常，返回菜单后仍可操作。为该应用设置 renderer=gdi，覆盖游戏窗口与视频子窗口混合呈现的黑屏；Quartz child Left/Top 坐标转换修复了向右偏移和裁切。双位宽坐标回归探针通过，32 位修复前对照失败。汉化入口在启动时触发嵌套异常，保留为未解决项。用户反馈与运行事件证据分别记录在 `haruoto-test-results.json`。


## 《青空下的加缪》实际游戏验证（2026-10-12）

使用游戏副本、独立 prefix 和 `青い空のカミュ.exe` 入口，用户确认标题菜单正常、OP 动态画面完整且声音正常、结束后菜单仍可操作。日志确认 WMV3 + WMA v2，经 WMVCore / WineDMO 解码、VMR9 呈现。沿用现有补丁版 Wine 和默认应用配置。日志记录 demuxer EOF 与进程退出码 0；用户反馈和 EC_COMPLETE 检测结果分别保存在 `camus-test-results.json`。


## Rewrite+ 验证（2026-10-12）

汉化入口、原版入口及直接启动 SiglusEngine 均在视频阶段之前触发 `rosetta error: unsupported privilege level: 104`。异常日志包含 WoW64 指令异常处理路径，具体根因继续待查。游戏内播放保留为待验证项。

游戏副本的 `mov/op00.wmv`（WMV3/WMA v2，1280×720）和 `mov/op01.mpg`（MPEG-1/MP2，1280×720）均通过 32 位默认渲染探针的 20 秒播放测试，用户确认动态画面完整、声音正常；RenderFile、Run、Stop 返回 S_OK。测试采用主动停止，完整自然结束保留独立验证。详情见 `rewrite-test-results.json`。
