# GTA VI 原生手机三合一扩展包（网易云音乐 + 哔哩哔哩 + 罪城扑克俱乐部）

> **GitHub 项目地址**：https://github.com/JINGHAN0711/gtavi-phone-apps  
> **最新版本下载（Releases）**：https://github.com/JINGHAN0711/gtavi-phone-apps/releases

一个基于 **ViceHook 0.36.0+** 打造的 GTA VI 原生手机多 App 扩展合集。在游戏手机桌面无缝融合 **网易云音乐**、**哔哩哔哩（测试版）** 与 **罪城扑克俱乐部（经典三人斗地主 + 无限注德州扑克 · 测试版）** 三款原生应用，全部支持全手柄 / 键盘原生操控与随游戏自动启停。

![GTA VI 原生手机三合一扩展包实机效果展示](showcase.png)

---

## ✨ 三大原生手机 App 功能一览

### 1. 🎵 网易云音乐（稳定版）
- **暗夜毛玻璃 UI + 高清封面**：贴合 GTA VI 美术风格，自动同步当前歌曲的 300×300 圆角专辑封面、歌名、歌手、歌单与实时进度条。
- **全手柄 / 键盘原生操作**：
  - 手机内：`十字键 上/下` 选择，`左/右` 切歌，`A / ×`（回车/空格）确认，`B / ○`（退格/ESC）返回。
  - 全局快捷键（有小键盘）：`小键盘 5` 播放/暂停，`4/6` 上/下一首，`8/2` 音量加/减，`9` 切换歌单。
  - 全局快捷键（无小键盘）：`PageUp` 上一首，`PageDown` 下一首，`End` 播放/暂停，`Home` 切换歌单。
- **车载蓝牙自动联动**：上车自动连接车机播放并静音原版车载电台，下车自动暂停（可在 App 内或 `F4 → Lua mods → 网易云音乐` 随时开关）。
- **网易云官方双语歌词字幕**：播放音乐时在屏幕下方以游戏字幕风格同步显示网易云官方原版歌词（白色）与官方翻译歌词（暖黄色），两侧带 `🎵` 标识与剧情字幕区分，支持在手机 App 菜单内一键开关。

### 2. 📺 哔哩哔哩（v1.2.0-beta.1 新增 · 测试版）
- **官方白天白粉 UI**：2×3 六宫格热门推荐瀑布流，BVID 绑定独立高清封面，自动识别并分别适配**横屏视频详情页**（含相关推荐）与**竖屏短视频页**（含抗锯齿圆角遮罩）。
- **30 FPS 音画同步流媒体播放**：基于 B 站 DASH 分段流媒体与 8 槽 GPU 动态纹理环形缓冲（BGRA 直出），长视频亦可约 1 秒起播、久看不卡死。
- **完整中文搜索 + 断点记忆**：支持原生 Windows IME 中文/大写/BV 号搜索弹窗（搜索完自动切回游戏焦点），自动记忆当前页码、光标与音量，收起手机自动暂停、再次打开续播。
- **全手柄交互**：十字键选视频/边缘翻页，播放页统一白色底部媒体控制坞，支持播放/暂停、快进/快退 ±10 秒、音量 ±10% 与返回。

### 3. 🃏 罪城扑克俱乐部：斗地主 + 德州扑克（v1.2.0-beta.1 新增 · 测试版）
- **二合一原生扑克游戏**：内置完整**经典三人斗地主**（叫分抢地主、出牌提示、炸弹/连对/飞机等全牌型判定）与**无限注德州扑克**（翻前/翻牌/转牌/河牌四街下注、边池结算、加注步进调额与全下摊牌）。
- **三账户筹码体系**：支持**欢乐豆**、**游戏内现金钱包**与**银行账户**三套货币自由切换，搭配轻量插件 `DouDizhuCashBridge.asi` 与游戏内真实资金实时联动结算。
- **精品赌场视觉**：专属桌面大厅封面、牌背与人物头像，全手柄十字键流畅操作。

### 4. 🔗 统一桌面图标与随游戏自启自退
- **零开机自启 / 随游戏自启自退**：内置 `NetEasePhoneBridge.asi`，启动游戏时静默拉起网易云与 B 站后台桥接服务，关闭游戏后自动退出不留后台，**兼容任意支持 ViceHook 的启动器（Vodka 转译版 / Vodka 原生版 / Beer / LMB 等）**。
- **桌面三图标统一管理**：网易云、哔哩哔哩、扑克自动按固定顺序排布于手机桌面第 4 行第 2/3/4 列，支持单脚本热重载不乱序。

---

## 📦 前置依赖

本 Mod 便携包不包含以下基础组件，请按需下载安装：

1. **必装：[ViceHook 0.36.0+](https://github.com/0x000NULL/vicehook/releases)**（by [@0x000NULL](https://github.com/0x000NULL)，需包含 `ViceHook.dll`、`ViceLua.asi`、`ViceMenu.asi`、`ViceModSdk.asi`）
2. **网易云必装：[gtavi-netease-radio (`NetEaseRadio.asi`)](https://github.com/VideoStarVox/gtavi-netease-radio/releases)**（by [@VideoStarVox](https://github.com/VideoStarVox)，负责网易云账号登录与本地 `http://127.0.0.1:16380` 音频播放服务）
3. **B 站视频解码必装：`ffmpeg.exe`**（仅使用哔哩哔哩视频播放时需要；请将 `ffmpeg.exe` 加入系统 `PATH`，或直接放到 `mods\scripts\z-bilibili-phone\ffmpeg.exe`）

---

## 🛠️ 安装教程

1. 解压本压缩包，将里面的 `mods` 文件夹**直接复制并合并**到你的 GTA VI 启动器根目录（例如 `F:\vodka\` 或其他启动器的根目录，与已有的 `mods` 文件夹合并）。
   ```text
   mods/
   ├── NetEasePhoneBridge.asi                 # 随游戏自动启停网易云与 B 站桥接服务
   ├── DouDizhuCashBridge.asi                 # 扑克游戏内现金/银行账户桥接插件
   └── scripts/
       ├── netease-phone/                     # 网易云音乐 + 桌面三图标统一管理
       ├── z-bilibili-phone/                  # 哔哩哔哩原生手机 App (测试版)
       └── zz-doudizhu-phone/                 # 罪城扑克俱乐部：斗地主 + 德州扑克 (测试版)
   ```
2. **按需完成前置配置**：
   - 使用网易云音乐：首次请先运行 `mods\NetEaseRadio\NetEaseRadioWeb.exe`（或进游戏后打开 `http://127.0.0.1:16380`）扫码登录网易云账号。
   - 使用哔哩哔哩：确保电脑 `PATH` 中有 `ffmpeg.exe`，或将 `ffmpeg.exe` 放入 `mods\scripts\z-bilibili-phone\` 目录。
3. 正常启动游戏即可（无需手动运行任何 `.cmd` / `.ps1` 脚本），进游戏掏出手机即可在桌面第 4 行看到「网易云音乐」「哔哩哔哩」「扑克」三个图标！

---

## ⚠️ 测试版已知说明（v1.2.0-beta.1）

- 本版本为 **测试版（Pre-release）**，首次整合「哔哩哔哩」与「罪城扑克俱乐部」两款全新大型原生手机 App。
- 哔哩哔哩目前使用未登录态获取热门与搜索接口，依赖本地 `ffmpeg.exe` 解码流媒体。
- 如遇从某些原版手机 App 返回桌面时图标延迟显示，轻推一次十字键即可立即刷新。

---

## 🙏 致谢（Credits & Acknowledgements）

本 Mod 的实现离不开以下开源项目与社区开发者的基础工作，特此致谢并附上原项目发布页链接：

1. **[ViceHook](https://github.com/0x000NULL/vicehook)**（[Releases 发布页](https://github.com/0x000NULL/vicehook/releases) · by [@0x000NULL](https://github.com/0x000NULL)）
   - 提供了 GTA VI 的 Lua 脚本引擎、原生手机 App 注册（`vh.phone_app_add`）、动态像素纹理（`vh.pixels`）、图层绘制（`vh.draw`）、手柄输入接管（`vh.pad` / `vh.block_pad`）以及热重载框架。
2. **[gtavi-netease-radio (`NetEaseRadio.asi`)](https://github.com/VideoStarVox/gtavi-netease-radio)**（[Releases 发布页](https://github.com/VideoStarVox/gtavi-netease-radio/releases) · by [@VideoStarVox](https://github.com/VideoStarVox)）
   - 提供了 GTA VI 游戏内网易云音乐账号登录、音频解码播放引擎以及本地 HTTP 控制接口（`http://127.0.0.1:16380`）。
3. **[Vodka Continued](https://codefloe.com/ClemEsBot1/vodka-continued)**（[Releases 发布页](https://codefloe.com/ClemEsBot1/vodka-continued/releases) · by `ClemEsBot1`）
   - 提供了稳定高效的启动器与 Mod 加载环境，全部开发与实机测试均在该环境下完成。
4. **网易云音乐官方歌词接口**（`music.163.com/api/song/lyric`）与 **FFmpeg**
   - 分别提供官方双语 LRC 歌词数据与 B 站音视频流实时解码能力。

> **说明**：本压缩包内包含的所有 `.lua`、`.ps1`、`NetEasePhoneBridge.asi` 与 `DouDizhuCashBridge.asi` 均为独立编写的扩展代码，未包含或修改任何前置插件的二进制文件。

---

## 📝 更新日志（Changelog）

### v1.2.0-beta.1 (2026-12-29) [测试版]
- **新增「哔哩哔哩」原生手机 App（测试版）**：
  - 官方白天白粉 UI、2×3 热门瀑布流、横屏/竖屏自动适配与抗锯齿圆角视频遮罩；
  - B 站 DASH 流媒体 30 FPS 音画同步播放（8 槽 GPU 动态纹理环形缓冲，BGRA 原生色彩不偏蓝、长视频秒开不卡顿）；
  - 新增支持中文输入法与大写/BV 号的原生搜索弹窗、页面断点记忆与收起手机自动暂停续播。
- **新增「罪城扑克俱乐部」原生手机 App（测试版）**：
  - 内置经典三人斗地主与无限注德州扑克二合一玩法，含完整 AI、提示与边池结算；
  - 新增 `DouDizhuCashBridge.asi`，支持欢乐豆、游戏内现金钱包与银行账户三套资金体系联动。
- **三 App 桌面图标统一管理与兼容优化**：
  - 统一由 `netease-phone` 管理桌面第 4 行三图标及底部名称胶囊，支持单脚本热重载自动按序重排不乱位；
  - 优化原版 App / 提醒事项返回桌面时的图标恢复逻辑，并改进 `bili_bridge.ps1` 的 `ffmpeg.exe` 通用便携路径探测。

### v1.1.0 (2026-12-28)
- **新增无小键盘全局快捷键**：开车或走路无需掏手机，直接按 `PageUp`（上一首）、`PageDown`（下一首）、`End`（播放/暂停）、`Home`（切换歌单）即可快速控歌，全面兼容 68/75/87 等无小键盘配列。
- **文档优化**：补充首次使用需通过 `mods\NetEaseRadio\NetEaseRadioWeb.exe` 扫码登录的指引，并完善原项目仓库与 Releases 直达链接。

### v1.0.0 (2026-12-28)
- 首个正式版本发布：GTA VI 原生手机网易云音乐 App、暗夜毛玻璃 UI 与 300×300 圆角专辑封面、全手柄/键盘控制、车载蓝牙自动联动、网易云官方双语歌词字幕（App 内一键开关），以及 `NetEasePhoneBridge.asi` 随游戏自启自退与全启动器通用适配。
