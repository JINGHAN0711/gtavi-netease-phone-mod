# GTA VI 网易云音乐原生手机 App + 车机蓝牙联动 + 双语歌词字幕 Mod

> **GitHub 项目地址**：https://github.com/JINGHAN0711/gtavi-netease-phone-mod  
> **最新版本下载（Releases）**：https://github.com/JINGHAN0711/gtavi-netease-phone-mod/releases

一个基于 **ViceHook 0.36.0+** 与 **NetEaseRadio** 打造的 GTA VI 游戏内网易云音乐扩展 Mod。将网易云音乐完整融入游戏原生手机桌面，支持手柄/键盘直接操控、高清专辑封面、上车自动连车机蓝牙、游戏内官方双语歌词字幕，以及随游戏自动启动与退出。

---

## ✨ 主要功能

- **原生手机桌面融合**：在 GTA VI 游戏手机桌面新增「网易云音乐」高清图标，打开其他 App 时自动隐藏不穿帮。
- **暗夜毛玻璃 UI + 高清封面**：贴合 GTA VI 美术风格，自动同步当前歌曲的 300×300 圆角专辑封面、歌名、歌手、歌单与实时进度条。
- **全手柄 / 键盘原生操作**：
  - 手机内：`十字键 上/下` 选择，`左/右` 切歌，`A / ×`（回车/空格）确认，`B / ○`（退格/ESC）返回。
  - 全局快捷键（有小键盘）：`小键盘 5` 播放/暂停，`4/6` 上/下一首，`8/2` 音量加/减，`9` 切换歌单。
  - 全局快捷键（无小键盘）：`PageUp` 上一首，`PageDown` 下一首，`End` 播放/暂停，`Home` 切换歌单。
- **车载蓝牙自动联动**：上车自动连接车机播放并静音原版车载电台，下车自动暂停（可在 App 内或 `F4 → Lua mods → 网易云音乐` 随时开关）。
- **网易云官方双语歌词字幕**：播放音乐时在屏幕下方以游戏字幕风格同步显示网易云官方原版歌词（白色）与官方翻译歌词（暖黄色），两侧带 `🎵` 标识与剧情字幕区分，支持在手机 App 菜单内一键开关。
- **零开机自启 / 随游戏自启自退**：内置 2 KB 原生插件 `NetEasePhoneBridge.asi`，启动游戏时无黑框静默拉起桥接，关闭游戏后自动退出不留后台，**兼容任意支持 ViceHook 的启动器（Vodka 转译版 / Vodka 原生版 / Beer / LMB 等）**。

---

## 📦 前置依赖（必须先安装）

本 Mod 本身不包含以下两个基础组件，请先前往原项目发布页下载并安装到你的启动器 `mods\` 目录中：

1. **[ViceHook 0.36.0+](https://github.com/0x000NULL/vicehook/releases)**（by [@0x000NULL](https://github.com/0x000NULL)，需包含 `ViceHook.dll`、`ViceLua.asi`、`ViceMenu.asi`、`ViceModSdk.asi`）
2. **[gtavi-netease-radio (`NetEaseRadio.asi`)](https://github.com/VideoStarVox/gtavi-netease-radio/releases)**（by [@VideoStarVox](https://github.com/VideoStarVox)，负责网易云账号登录与本地 `http://127.0.0.1:16380` 音频播放服务）

---

## 🛠️ 安装教程

1. 解压本压缩包，你会看到一个 `mods` 文件夹，目录结构如下：
   ```text
   mods/
   ├── NetEasePhoneBridge.asi                 # 随游戏自动启动桥接的轻量插件
   └── scripts/
       └── netease-phone/
           ├── main.lua                       # 手机 App、UI、手柄、车机与双语字幕主脚本
           ├── bridge.ps1                     # 本地接口、封面圆角处理与官方歌词同步脚本
           └── netease_icon_v4.png            # 256×256 高清网易云图标
   ```
2. 将整个 `mods` 文件夹**直接复制并合并**到你的 GTA VI 启动器根目录（例如 `F:\vodka\` 或其他启动器的根目录，与已有的 `mods` 文件夹合并）。
3. 正常启动游戏（无需手动运行任何 `.cmd` 或 `.ps1` 脚本）：
   - 首次使用请先运行 `mods\NetEaseRadio\NetEaseRadioWeb.exe`（或进游戏后在浏览器打开 `http://127.0.0.1:16380`）扫码完成网易云音乐账号登录。
   - 进游戏后掏出手机，即可在桌面看到「网易云音乐」图标，选中打开即可使用！

---

## ❓ 常见问题

- **Q：支持哪些启动器？**
  - A：支持 **Vodka Continued（转译版与原生版）**，以及任何支持加载 **ViceHook 0.36.0+** 和 **`NetEaseRadio.asi`** 的 GTA VI 启动器。本包已采用全相对路径与通用端口心跳检测，无需修改任何路径即可即装即用。
- **Q：打开 App 显示「请运行桥接脚本同步歌曲」怎么办？**
  - A：请确认 `mods\NetEasePhoneBridge.asi` 已放入 `mods` 根目录，且 `NetEaseRadio.asi` 已正常加载并监听 `127.0.0.1:16380`。如果系统拦截了 PowerShell 脚本执行，也可手动右键以管理员运行一次 `bridge.ps1` 测试。
- **Q：如何关闭/开启双语歌词字幕或车机联动？**
  - A：直接在游戏手机里的「网易云音乐」App 菜单最下方切换即可，也可以按 `F4 → Lua mods → 网易云音乐` 进行更细致的设置（如上车自动连、下车自动暂停、静音原版电台）。

---

## 🙏 致谢（Credits & Acknowledgements）

本 Mod 的实现离不开以下开源项目与社区开发者的基础工作，特此致谢并附上原项目发布页链接：

1. **[ViceHook](https://github.com/0x000NULL/vicehook)**（[Releases 发布页](https://github.com/0x000NULL/vicehook/releases) · by [@0x000NULL](https://github.com/0x000NULL)）
   - 提供了 GTA VI 的 Lua 脚本引擎、原生手机 App 注册（`vh.phone_app_add`）、图层绘制（`vh.draw`）、手柄输入接管（`vh.pad` / `vh.block_pad`）以及热重载框架。
2. **[gtavi-netease-radio (`NetEaseRadio.asi`)](https://github.com/VideoStarVox/gtavi-netease-radio)**（[Releases 发布页](https://github.com/VideoStarVox/gtavi-netease-radio/releases) · by [@VideoStarVox](https://github.com/VideoStarVox)）
   - 提供了 GTA VI 游戏内网易云音乐账号登录、音频解码播放引擎以及本地 HTTP 控制接口（`http://127.0.0.1:16380`），本 Mod 的所有播放控制、歌单切换与封面获取均基于其本地 API 扩展。
3. **[Vodka Continued](https://codefloe.com/ClemEsBot1/vodka-continued)**（[Releases 发布页](https://codefloe.com/ClemEsBot1/vodka-continued/releases) · by `ClemEsBot1`）
   - 提供了稳定高效的启动器与 Mod 加载环境，本 Mod 的全部开发与实机测试均在该环境下完成。
4. **网易云音乐官方歌词接口**（`music.163.com/api/song/lyric`）
   - 提供了官方原版 LRC 歌词与官方中文翻译歌词数据。

> **说明**：本压缩包内包含的 `main.lua`、`bridge.ps1` 与 `NetEasePhoneBridge.asi` 均为本次独立编写的胶水与界面扩展代码，仅通过公开 API 与上述前置插件交互，未包含或修改任何前置插件的二进制文件。

---

## 📝 更新日志（Changelog）

### v1.1.0 (2026-12-28)
- **新增无小键盘全局快捷键**：开车或走路无需掏手机，直接按 `PageUp`（上一首）、`PageDown`（下一首）、`End`（播放/暂停）、`Home`（切换歌单）即可快速控歌，全面兼容 68/75/87 等无小键盘配列。
- **文档优化**：补充首次使用需通过 `mods\NetEaseRadio\NetEaseRadioWeb.exe` 扫码登录的指引，并完善原项目仓库与 Releases 直达链接。

### v1.0.0 (2026-12-28)
- 首个正式版本发布：GTA VI 原生手机网易云音乐 App、暗夜毛玻璃 UI 与 300×300 圆角专辑封面、全手柄/键盘控制、车载蓝牙自动联动、网易云官方双语歌词字幕（App 内一键开关），以及 `NetEasePhoneBridge.asi` 随游戏自启自退与全启动器通用适配。
