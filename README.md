<p align="center">
  <img src="assets/banner.jpg" alt="Tessera —— 面向 Windows 11 的原生模块化桌面外壳" width="100%">
</p>

<p align="center">
  <a href="https://github.com/redstone-md/tessera/releases"><img alt="Release" src="https://img.shields.io/github/v/release/redstone-md/tessera?include_prereleases&style=flat-square&color=5b6cf0"></a>
  <a href="LICENSE"><img alt="License: GPL-3.0-only" src="https://img.shields.io/badge/license-GPL--3.0--only-3d4560?style=flat-square"></a>
  <img alt="Windows 11" src="https://img.shields.io/badge/Windows-11-2b5797?style=flat-square">
  <img alt="Rust" src="https://img.shields.io/badge/Rust-2024-b7410e?style=flat-square">
  <img alt="GPUI" src="https://img.shields.io/badge/UI-GPUI-1f8a70?style=flat-square">
</p>

<p align="center">
  <b>任务栏、程序坞、启动器、文件管理器、平铺、小组件与主题——全部由 GPU 原生绘制。</b><br>
  没有 WebView，没有 Electron，也不注入 DLL。一个 Rust 进程，接管资源管理器日常使用的那些界面。
</p>

<p align="center">
  <b>中文</b> · <a href="https://github.com/redstone-md/tessera#readme">English（上游原文）</a>
</p>

---

> [!NOTE]
> 本仓库是 [Cici0225](https://github.com/Cici0225) 的 fork，基于上游 `redstone-md/tessera` 的 v0.4.4，由 `patches/apply.ps1` 打上本地改动后经 GitHub Actions 编译发布（Release 标签为 `patched-N`）。每一项改动与修复见 **[CHANGELOG.zh.md](https://github.com/Cici0225/tessera/blob/patched-menu/CHANGELOG.zh.md)**；上游项目见 [redstone-md/tessera](https://github.com/redstone-md/tessera)。

> [!NOTE]
> Tessera 还很年轻，迭代很快。下面列出的功能在代码里都已存在；[docs/FEATURES.md](docs/FEATURES.md) 逐项记录了哪些已在运行中的外壳上验证过、哪些还没有。

## 目录

- [为什么选 Tessera](#为什么选-tessera)
- [功能一览](#功能一览)
- [文件管理器](#文件管理器)
- [主题](#主题)
- [插件](#插件)
- [安装](#安装)
- [配置](#配置)
- [从源码构建](#从源码构建)
- [文档](#文档)
- [参与贡献](#参与贡献) · [许可协议](#许可协议)

## 为什么选 Tessera

|  |  |
| --- | --- |
| **原生、轻快** | 用 Rust 写在 [GPUI](https://www.gpui.rs) 上——Zed 的 GPU 加速 UI 框架。任务栏只在显示内容变化时重绘；列表只绘制视野内的行。 |
| **模块化** | 每个界面都是由 TOML 布局摆放的一组小组件。可以拖动重排，也可以手写布局；改动即时生效。 |
| **可扩展且安全** | 插件是 WebAssembly 组件，运行在 [Wasmtime](https://wasmtime.dev) 沙箱中，网络与文件的权限逐项显式授权。 |
| **诚实** | 做不到的功能会直接说明。不造假；每一条限制都写清楚。 |
| **可恢复** | 无论 Tessera 以何种方式退出，看门狗都会把 Windows 任务栏恢复回来。不向其他进程注入任何东西。 |

Tessera 以 [Seelen UI](https://github.com/eythaann/Seelen-UI) 作为功能参照，独立实现，外观采用 Material 3 Expressive 风格。

## 功能一览

| 区域 | 你能得到什么 |
| --- | --- |
| **顶栏与程序坞** | 每块显示器顶部或底部的浮动胶囊或平贴任务栏，支持自动隐藏、游戏中自动隐藏、拖动排列小组件、固定应用（带通知角标与跳转列表）、窗口预览。 |
| **启动器与开始菜单** | 开始菜单与商店应用以磁贴呈现，文件走 Windows 搜索索引，可直接进设置页；支持固定应用与电源操作。 |
| **文件管理器** | 替代资源管理器窗口：详细列表与图标两种视图、调用系统自身的复制/移动/删除、共享的文件剪贴板、就地重命名、属性、在此打开终端。[详见下文。](#文件管理器) |
| **窗口管理** | 默认浮动；可选平铺（`master`、`columns`、`rows`、`grid`、`monocle`），支持间距与动画位移；按方向聚焦与交换；自带工作区，或用 Windows 虚拟桌面加总览。 |
| **切换器** | 替代 Alt+Tab，带实时窗口缩略图。 |
| **快捷设置** | Wi‑Fi（连接、输密码）、VPN、蓝牙、按应用与设备调音量、麦克风、通过 DDC/CI 调亮度、HDR、电源计划、浅色/深色模式。 |
| **状态显示** | 时钟与日历、通知中心与横幅、带封面的媒体控制、托盘图标、CPU、内存、电池、磁盘与网络计量、键盘布局、回收站、更新。 |
| **桌面** | 壁纸（图片、幻灯片、视频）、桌面小组件卡片、音量浮层。 |
| **个性化** | 21 套主题、取 Windows 强调色、WCAG 对比度保护、所有动效使用弹簧曲线、图标替换、六种界面语言。 |
| **自动化** | 全局快捷键与命令行（`tessera popup`、`tiling`、`focus`、`move`、`dock`、`files`、`restart`、`quit`）。 |
| **插件市场** | 可从注册表安装 16 个插件与 21 套主题，带预览图、校验和与权限确认。 |

## 文件管理器

<img src="assets/files.png" width="72" align="right" alt="">

Tessera 自带文件管理器，目标是完全取代资源管理器窗口。

- **打开方式**：`Win+E`（可把 `files = "~"` 绑到任意键）、`files` 小组件、`tessera files [文件夹]`，或用户菜单与启动器里的任意文件夹。
- **导航**：后退、前进、上一级，可点的路径分段或直接输入路径（`Ctrl+L`），实时过滤（`Ctrl+F`），侧边显示常用位置与磁盘，以及带各盘占用条的「此电脑」。
- **文件操作**与资源管理器一致：打开、剪切/复制/粘贴（与资源管理器的剪贴板双向互通）、删除到回收站或永久删除、就地重命名（`F2`）、新建文件夹（`Ctrl+Shift+N`）、属性（`Alt+Enter`）、在终端中打开、显示隐藏文件（`Ctrl+H`）、多窗口（`Ctrl+N`）。
- **大文件夹也快**：目录读取不在 UI 线程，只绘制可见行，图标按文件类型缓存并每帧加载十几个，只有在 Windows 报告变化时才重新读取。
- **安全**：复制、移动、删除都走 Windows Shell，所以会出现系统的进度与冲突对话框，且每个操作都能在资源管理器里撤销。

标签页、拖放、图片预览与深度搜索是后续计划。完整清单与尚未完成的部分见 [docs/FEATURES.md](docs/FEATURES.md)。

## 主题

每套主题都定义颜色、形状、间距、字体与动效。可在**设置 → 主题**中安装，或把 [`themes/`](themes) 里的文件复制到 `%APPDATA%\tessera\themes\`。每套主题都配有一张壁纸，位于 [`registry/wallpapers/`](registry/wallpapers)。

<table>
<tr>
<td><img src="registry/previews/aurora.jpg" alt="Aurora"><br><b>Aurora</b> · 夜青与紫罗兰</td>
<td><img src="registry/previews/glacier.jpg" alt="Glacier"><br><b>Glacier</b> · 冰蓝，浅色</td>
<td><img src="registry/previews/paper.jpg" alt="Paper"><br><b>Paper</b> · 暖纸上的墨色，扁平</td>
</tr>
<tr>
<td><img src="registry/previews/nebula.jpg" alt="Nebula"><br><b>Nebula</b> · 洋红与靛蓝</td>
<td><img src="registry/previews/sakura.jpg" alt="Sakura"><br><b>Sakura</b> · 柔和粉，圆润</td>
<td><img src="registry/previews/terminal.jpg" alt="Terminal"><br><b>Terminal</b> · 荧光绿，等宽</td>
</tr>
<tr>
<td><img src="registry/previews/ocean.jpg" alt="Ocean"><br><b>Ocean</b> · 藏青与水青</td>
<td><img src="registry/previews/sandstone.jpg" alt="Sandstone"><br><b>Sandstone</b> · 陶土色，浅色</td>
<td><img src="registry/previews/oled.jpg" alt="OLED"><br><b>OLED</b> · 纯黑，静止</td>
</tr>
</table>

<details>
<summary><b>全部 21 套主题</b></summary>

| 主题 | 明暗 | 特点 |
| --- | --- | --- |
| [Arcade](registry/previews/arcade.jpg) | 深色 | 方形像素，红霓虹与青色 |
| [Aurora](registry/previews/aurora.jpg) | 深色 | 夜青与紫罗兰 |
| [Citrus](registry/previews/citrus.jpg) | 浅色 | 柠檬与青柠，活泼 |
| [Compact](registry/previews/compact.jpg) | 深色 | 小巧、方正、安静 |
| [Ember](registry/previews/ember.jpg) | 深色 | 炭黑与炽橙 |
| [Expressive](registry/previews/expressive.jpg) | 深色 | 更大、更圆、更有生气 |
| [Forest](registry/previews/forest.jpg) | 深色 | 苔绿 |
| [Glacier](registry/previews/glacier.jpg) | 浅色 | 冰蓝 |
| [High Contrast](registry/previews/contrast.jpg) | 深色 | 黑与信号黄 |
| [Lilac](registry/previews/lilac.jpg) | 浅色 | 淡紫粉彩 |
| [Mocha](registry/previews/mocha.jpg) | 深色 | 咖啡与焦糖 |
| [Nebula](registry/previews/nebula.jpg) | 深色 | 洋红与靛蓝 |
| [OLED](registry/previews/oled.jpg) | 深色 | 纯黑，扁平 |
| [Ocean](registry/previews/ocean.jpg) | 深色 | 藏青与水青 |
| [Paper](registry/previews/paper.jpg) | 浅色 | 纸上的墨色，扁平 |
| [Sakura](registry/previews/sakura.jpg) | 浅色 | 樱花粉 |
| [Sandstone](registry/previews/sandstone.jpg) | 浅色 | 陶土与沙色 |
| [Sunset](registry/previews/sunset.jpg) | 深色 | 紫下的橙 |
| [Synthwave](registry/previews/synthwave.jpg) | 深色 | 霓虹粉与青 |
| [Terminal](registry/previews/terminal.jpg) | 深色 | 荧光绿，等宽字体 |
| [Void](registry/previews/void.jpg) | 深色 | 扁平安静，适合平铺 |

</details>

预览图是用 [`registry/preview.py`](registry/preview.py) 从各主题文件渲染出的示意图，不是截图。

## 插件

插件为任务栏增加小组件与浮层。它们在沙箱中运行，只能访问其清单里写明的网络与文件；安装前市场会列出这些权限。

<table>
<tr>
<td width="25%" valign="top"><img src="registry/weather/icon.png" width="56" alt=""><br><b>天气</b><br><sub>配置里指定地点的当前与未来几日天气，数据来自 Open-Meteo。</sub><br><code>weather</code></td>
<td width="25%" valign="top"><img src="registry/air-quality/icon.png" width="56" alt=""><br><b>空气质量</b><br><sub>配置里指定地点的欧洲空气质量指数、颗粒物与臭氧，数据来自 Open-Meteo。</sub><br><code>air-quality</code></td>
<td width="25%" valign="top"><img src="registry/pomodoro/icon.png" width="56" alt=""><br><b>番茄钟</b><br><sub>任务栏上的专注计时：工作与休息轮换，统计今天完成的轮数，重启后继续计时。</sub><br><code>pomodoro</code></td>
<td width="25%" valign="top"><img src="registry/breaks/icon.png" width="56" alt=""><br><b>护眼提醒</b><br><sub>提醒你离开屏幕歇一会儿，默认每二十分钟一次，可自行更改。</sub><br><code>breaks</code></td>
</tr>
<tr>
<td width="25%" valign="top"><img src="registry/habits/icon.png" width="56" alt=""><br><b>习惯打卡</b><br><sub>在浮层里勾选每日习惯，连续天数在重启后保留。</sub><br><code>habits</code></td>
<td width="25%" valign="top"><img src="registry/countdown/icon.png" width="56" alt=""><br><b>倒数日</b><br><sub>距配置里指定日期的剩余时间，最近的一个显示在任务栏上。</sub><br><code>countdown</code></td>
<td width="25%" valign="top"><img src="registry/world-clock/icon.png" width="56" alt=""><br><b>世界时钟</b><br><sub>其他地点的当前时间，按配置里指定的 UTC 偏移计算。</sub><br><code>world-clock</code></td>
<td width="25%" valign="top"><img src="registry/moon/icon.png" width="56" alt=""><br><b>月相</b><br><sub>月相、被照亮的比例，以及下次满月或新月的时间，离线计算。</sub><br><code>moon</code></td>
</tr>
<tr>
<td width="25%" valign="top"><img src="registry/crypto/icon.png" width="56" alt=""><br><b>加密货币行情</b><br><sub>币价及 24 小时涨跌，数据来自 CoinGecko。</sub><br><code>crypto</code></td>
<td width="25%" valign="top"><img src="registry/exchange/icon.png" width="56" alt=""><br><b>汇率</b><br><sub>以某一基准货币换算的汇率，数据来自 ExchangeRate-API，每日更新。</sub><br><code>exchange</code></td>
<td width="25%" valign="top"><img src="registry/github-stats/icon.png" width="56" alt=""><br><b>GitHub 数据</b><br><sub>配置里指定仓库的星标数、复刻数与未关闭议题数。</sub><br><code>github-stats</code></td>
<td width="25%" valign="top"><img src="registry/hacker-news/icon.png" width="56" alt=""><br><b>Hacker News</b><br><sub>Hacker News 的热门条目及其得分与评论数。</sub><br><code>hacker-news</code></td>
</tr>
<tr>
<td width="25%" valign="top"><img src="registry/ai-limits/icon.png" width="56" alt=""><br><b>AI 用量</b><br><sub>Claude、Codex、OpenRouter、DeepSeek 的额度剩余与重置时间。</sub><br><code>ai-limits</code></td>
<td width="25%" valign="top"><img src="registry/device-battery/icon.png" width="56" alt=""><br><b>设备电量</b><br><sub>示例插件：任务栏上显示某个蓝牙设备的电量，浮层里显示全部已配对设备。</sub><br><code>device-battery</code></td>
<td width="25%" valign="top"><img src="registry/dice/icon.png" width="56" alt=""><br><b>骰子</b><br><sub>掷骰子、抛硬币，以及在心里默问后给出的回答，离线可用。</sub><br><code>dice</code></td>
<td width="25%" valign="top"><img src="registry/counter/icon.png" width="56" alt=""><br><b>计数器</b><br><sub>示例插件：统计按钮被按了多少次，任务栏与专属浮层都有显示。</sub><br><code>counter</code></td>
</tr>
</table>

可以用任何能编译成 WebAssembly 组件的语言写自己的插件；[`extensions/kit`](extensions/kit) 为 Rust 插件提供绑定与一个轻量 UI 构建器。详见 [docs/EXTENSIONS.md](docs/EXTENSIONS.md)。

## 安装

1. 从[最新发布](https://github.com/redstone-md/tessera/releases)下载 `tessera-win64.zip` 并解压到任意位置。
2. 运行 `tessera.exe`。Tessera 运行期间 Windows 任务栏会隐藏，退出后自动恢复。
3. 点任务栏上的齿轮打开**设置**：选择布局（`macOS`、`Windows`、`Void`）、主题与语言。

要退出，用设置最下方的**退出**，或运行 `tessera quit`。需要 Windows 11。

## 配置

Tessera 读取 `%APPDATA%\tessera\config.toml`，任何改动约两秒内生效，无需重启；只有正在运行的扩展会沿用启动时的设置，直到 Tessera 再次启动。

```toml
theme = "aurora"
windows_key = "launcher"

[[surface]]
edge = "top"
thickness = 44
start  = ["workspaces", "focused"]
center = [{ widget = "clock", popup = "calendar" }]
end    = ["tray", "files", "network", { widget = "volume", popup = "sound" }, "disk", "battery"]

[[key]]
press = "win+e"
files = "~"

[tiling]
enabled = true
layout = "master"
```

带注释的[默认配置](crates/tessera/src/default_config.toml)列出了所有选项；[docs/CONFIGURATION.md](docs/CONFIGURATION.md) 讲解布局、浮层、卡片、主题与语言。

## 从源码构建

需要稳定版 Rust（MSVC 工具链）与 Windows SDK。

```sh
cargo run --release
```

插件单独编译为 WebAssembly：

```sh
rustup target add wasm32-unknown-unknown
sh registry/update.sh
```

只有推送形如 `v0.3.0` 的标签时，CI 才会构建并发布；发布前会先检查格式、运行 lint、跑测试并构建所有插件。

## 文档

| 文档 | 内容 |
| --- | --- |
| [docs/FEATURES.md](docs/FEATURES.md) | 每个界面与小组件的细节，以及哪些验证过、哪些没有 |
| [docs/CONFIGURATION.md](docs/CONFIGURATION.md) | 布局、浮层、卡片、主题、语言、文件管理器 |
| [docs/EXTENSIONS.md](docs/EXTENSIONS.md) | 插件模型、权限、注册表与示例 |
| [docs/DECLARED-SETTINGS.md](docs/DECLARED-SETTINGS.md) | 扩展与主题声明的设置，以及设置界面如何呈现它们 |
| [docs/THEMES.md](docs/THEMES.md) | 主题文件、主题的分层及其设置 |
| [CONTEXT.md](CONTEXT.md) | 项目的术语表 |

## 参与贡献

欢迎提交议题与拉取请求。项目的通用语言是英语；请先阅读[贡献指南](CONTRIBUTING.md)、[行为准则](CODE_OF_CONDUCT.md)与[安全策略](SECURITY.md)。

早先基于 Slint 的实现仍保留在 [`v0.1.0-alpha.22`](https://github.com/redstone-md/tessera/releases/tag/v0.1.0-alpha.22) 标签，已不再维护。

## 许可协议

Copyright © 2026 Tessera contributors。以 **GNU 通用公共许可证第 3 版（仅此版本）** 授权——见 [LICENSE](LICENSE)。第三方组件保留各自的许可。
