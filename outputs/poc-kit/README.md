# macOS Wine 多媒体 PoC

这套构建用于 Apple Silicon 上的 GE-Proton 11 多媒体移植验证。包含 x86-64 macOS Wine、i386/x86_64 Windows 模块、局部 FFmpeg/FreeType、两种位宽的测试探针和 8 秒 WMV2/MPEG-1/PCM 样本。本机播放测试及用户画面反馈记录见下文。

`baseline/` 是上游 Wine 11.0；`media/` 是 GE-Proton 11-7 锁定的 Valve Wine 加 64 个多媒体补丁和必要的 macOS 构建调整。两版分别保存 prefix、缓存和日志；启动脚本停用自动宿主菜单快捷方式生成。两个源分支存在版本及 Proton 改动差异；比较结果可用于排查，补丁因果判断应继续使用同基底的对照构建。

## 已验证的播放路径（2026-10-12）

本机 `media` 构建的 32 位、64 位默认 VMR7 和显式 GDI 路径均由用户确认动态画面、音频正常。默认路径播放原始 8 秒 WMV2/WMA v2 与 MPEG-1/MP2 样片，两种位宽均产生 `EC_COMPLETE`（事件 1），`Stop` 成功，进程退出码为 0。详细证据见 `playback-test-results.json`。

```bash
./probe.sh media x86 play wmv2 default
./probe.sh media x64 play wmv2 default
./probe.sh media x86 play mpeg1 default
./probe.sh media x64 play mpeg1 default
```

`macos-vmr7-window.patch` 将 macOS 默认 VMR7 的视频表面放入系统内存，通过窗口 DC 呈现帧。它为 macOS 的软件 DirectDraw 请求启用 WineD3D 的 NO3D 路径，覆盖 32 位 OpenGL 能力检测崩溃及原始主表面呈现造成的透明窗口。补丁同时修改 Quartz 和 DirectDraw，包内双位宽模块已更新。原有 OpenGL 原生模块保留；实验性 OpenGL 改动保存于项目 `work/poc`。

GDI 入口可用于继续定位实际游戏的渲染差异。VMR9、Media Foundation 与实际游戏效果各有独立验证范围。为观察窗口而循环拼接的 60 秒临时样片曾出现 `EC_ERRORABORT`，本轮完整播放验证使用原始 8 秒样片。

## 直接运行

在 `wine-poc` 目录打开终端，执行：

```bash
# 32 位 DirectShow，WMV2 默认 renderer。
./probe.sh media x86 play wmv2 default

# 64 位 DirectShow，VMR7 / VMR9。
./probe.sh media x64 play wmv2 vmr7
./probe.sh media x64 play wmv2 vmr9

# WMVCore reader 和 MPEG-1。
./probe.sh media x86 reader wmv2
./probe.sh media x86 play mpeg1 default

# PCM 音频回归对照。
./probe.sh baseline x86 play pcm default
./probe.sh media x86 play pcm default

# 对比基线；媒体播放 2 秒后执行 Stop。
./probe.sh baseline x86 play wmv2 default
./probe.sh media x86 play wmv2 default 2000

# 使用实际游戏副本；工作目录自动设为 EXE 所在目录。
./run.sh media '/绝对路径/游戏副本/game.exe'
```

默认测试数据写到原项目的 `work/poc/user-tests`。指定另一处测试目录：

```bash
WINE_POC_DATA='/绝对路径/独立测试目录' ./probe.sh media x86 play wmv2 vmr7
```

首次启动自动创建 prefix。运行脚本打印实际 prefix 与日志路径。诊断日志默认包含 DLL 加载、Quartz、DMO 和 WMVCore；测量流畅度时可设置 `POC_WINEDEBUG=-all`。

## 你的验收记录

| 项目 | 记录内容 |
|---|---|
| 位宽 | x86 与 x64 进程均能启动；探针日志打印进程位宽 |
| 图像 | 动态图案连续显示，方向和颜色正确；保留截图或录屏 |
| 声音 | 测试样本包含 440 Hz 正弦波，记录是否播放和同步 |
| Graph | 日志记录 RenderFile、实际 filter、Run、event、Stop |
| 结束 | 自然完成、2 秒 Stop、连续启动三次均正常退出 |
| 实际游戏 | 记录 EXE、资源、位宽、工作目录、片头完成/跳过状态 |
| 回归 | 对已正常播放的游戏或样本分别运行 baseline 与 media |

WMVCore reader 探针记录输出数量、样本长度/时间戳和结束状态。该入口用于检查读取/解码路径，图像与声音通过 DirectShow 播放入口观察。

单独停止此实验的 Wine 服务：

```bash
WINEPREFIX='/打印出来的绝对prefix路径' \
  /usr/bin/arch -x86_64 './media/bin/wineserver' -k
```

## 构建范围

- 本机编译环境为 macOS 27.2、Apple clang 21 和 LLVM-mingw clang 22.1.8。当前宿主产物的最低系统版本为 macOS 27.0；较早系统需要设置对应 deployment target 后重建。
- Rosetta 执行 x86-64 宿主代码；Windows 模块包含 i386 与 x86_64。
- macOS 图形与声音使用 winemac/CoreAudio；Proton 的 Linux AMD AGS 模块在 macOS 配方中停用。当前 SDK 通过统一 `wine` 和 Mach-O 地址预留机制启动；额外 `loader64` 在此配方中停用。
- `macos-platform.patch` 为 loader 分配器、futex/NTSync、TEB 初始化、EGL 条件调用、Vulkan 日志线程编号、媒体缓存 pthread 头文件、Linux CPU 拓扑覆盖及一处间接跳转汇编语法提供宿主保护。macOS 使用源码已有的标准服务器同步路径和 GS 切换路径；这些运行行为由你的验收覆盖。
- FFmpeg 固定到 GE 的提交，启用本地 ASF/WMV/WMA、MPEG、AVI、MOV/WAV 和 H.264 的指定组件。网络媒体与额外 codec 需要扩展 FFmpeg 配方。
- 当前局部依赖配置省略 GnuTLS/MoltenVK。需要 schannel HTTPS 或 Vulkan 的应用应增加对应依赖。
- 原版的压缩媒体后端通常依赖 GStreamer；此局部构建省略 GStreamer，原版的压缩视频比较范围受此限制。本机双位宽基线 PCM 的 RenderFile 返回 0x80040218；Wave Parser 同样依赖 GStreamer。PCM 样片已验证补丁版音频，对照验证需加入 GStreamer 后重建基线。
- Wine 自带测试套件在本次产物中关闭；随包探针供手动验收。源码构建可调整 `--disable-tests` 选项后生成上游测试。
- 独立 prefix 负责 Wine 状态隔离。Wine 的 Z: 映射可以访问宿主文件，实际游戏请使用副本。

## 重建

在原项目根目录执行：

```bash
python3 outputs/poc-kit/prepare.py  # 使用新目录；默认 work/repro
bash outputs/poc-kit/build-deps.sh
bash outputs/poc-kit/build-wine.sh baseline
bash outputs/poc-kit/build-wine.sh media
bash outputs/poc-kit/build-probes.sh
bash outputs/poc-kit/generate-samples.sh
python3 outputs/poc-kit/package.py
python3 outputs/poc-kit/static-check.py
```

归档摘要见 `source-lock.json`、`dependency-lock.json`。局部安装日志保存在 `work/poc/logs`，打包的动态库路径及签名检查见 `packaging-audit.json`。已有源码准备目录可直接继续构建。

源码准备脚本同时展开原版与补丁版。补丁版构建脚本自动应用 macOS 平台补丁、VMR7 窗口呈现补丁并生成配置头、请求代码和 Vulkan 头文件；Vulkan XML 的摘要见 `vulkan-generation-lock.json`。

本目录的 Wine/FFmpeg/FreeType 等组件各自遵循其原始开源许可证。交付的 `wine-poc-rebuild.tar` 保存源码归档、工具归档、锁定摘要和构建配方；在新目录展开后按上述命令重建。构建需要 Xcode Command Line Tools、CMake 和 pkg-config；本机后两者来自 `/opt/homebrew/bin`。

## 扩展验证（2026-10-12）

双位宽 VMR9 的 WMV2 样片经用户确认动态画面、音频正常，完整播放结束；双位宽补丁版 PCM 经用户确认测试音正常。双位宽 WMVCore 各读取 359 个样本、两个输出，返回 NS_E_NO_MORE_SAMPLES。

`wow64-demuxer-cleanup.patch` 修正 WoW64 demuxer 销毁桥接的参数结构类型，消除 32 位释放时的访问异常。修复后的两种位宽 reader 均正常结束，32 位默认 WMV2 播放回归完成。源码、运行模块、摘要和日志见 `wow64-demuxer-cleanup-fix.json`。

实际游戏使用独立数据目录：

```bash
WINE_POC_DATA="$HOME/codes/ge-proton-macos-wine-poc/work/poc/game-tests" ./run.sh media "/绝对路径/游戏.exe"
```

Media Foundation API 与实际游戏继续保留独立验证范围。

## 《春天的足音》实际游戏验证

在游戏副本和独立 prefix 中，`haruoto.exe` 原始入口的 OP 已由用户确认画面完整、位置正确、音频正常，返回菜单后仍可操作。应用专属 `Direct3D/renderer=gdi` 配置解决游戏窗口与视频子窗口混合呈现的黑屏；`quartz-child-window-position.patch` 修正独立 Left/Top 设置时的屏幕坐标与父窗口坐标混用，消除向右偏移及裁切。双位宽回归探针通过，修复前 32 位探针可复现失败。

从项目根目录执行 `bash outputs/poc-kit/test-haruoto.sh` 可复用测试副本与专属配置。汉化入口 `春天的足音.exe` 在启动阶段触发嵌套异常，记录为独立未解决项。用户确认结束后菜单可操作；本轮日志的 `EC_COMPLETE` 证据单独保存在 JSON 中。详见 `haruoto-test-results.json`。


## 《青空下的加缪》实际游戏验证（2026-10-12）

使用游戏副本、独立 prefix 和 `青い空のカミュ.exe` 入口，用户确认标题菜单正常、OP 动态画面完整且声音正常、结束后菜单仍可操作。日志确认 WMV3 + WMA v2，经 WMVCore / WineDMO 解码、VMR9 呈现。沿用现有补丁版 Wine 和默认应用配置。日志记录 demuxer EOF 与进程退出码 0；用户反馈和 EC_COMPLETE 检测结果分别保存在 `camus-test-results.json`。


## Rewrite+ 验证（2026-10-12）

汉化入口、原版入口及直接启动 SiglusEngine 均在视频阶段之前触发 `rosetta error: unsupported privilege level: 104`。异常日志包含 WoW64 指令异常处理路径，具体根因继续待查。游戏内播放保留为待验证项。

游戏副本的 `mov/op00.wmv`（WMV3/WMA v2，1280×720）和 `mov/op01.mpg`（MPEG-1/MP2，1280×720）均通过 32 位默认渲染探针的 20 秒播放测试，用户确认动态画面完整、声音正常；RenderFile、Run、Stop 返回 S_OK。测试采用主动停止，完整自然结束保留独立验证。详情见 `rewrite-test-results.json`。
