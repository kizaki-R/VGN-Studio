<p align="center"><img src="docs/images/mark.png" width="84" height="84" alt="VGN Studio"></p>
<h1 align="center">VGN Studio</h1>
<p align="center"><strong>VGN Dragonfly 3 Master 的非官方控制中心</strong><br>从系统托盘或菜单栏切换 DPI、查看电量，无需打开主窗口。</p>
<p align="center">
  <a href="https://github.com/kizaki-R/VGN-Studio/releases/tag/v1.0.0"><img src="docs/images/version.svg" alt="v1.0.0"></a>
  <a href="https://github.com/kizaki-R/VGN-Studio/releases/download/v1.0.0/VGN-Studio-1.0.0-Windows-x64-Setup.exe"><img src="docs/images/windows.svg" alt="Windows x64"></a>
  <a href="https://github.com/kizaki-R/VGN-Studio/releases/download/v1.0.0/VGN-Studio-1.0.0-macOS-arm64.pkg"><img src="docs/images/macos.svg" alt="macOS arm64"></a>
  <a href="LICENSE"><img src="docs/images/license.svg" alt="Source license · MIT"></a>
  <a href="https://github.com/kizaki-R/VGN-Studio/releases/tag/v1.0.0"><img src="docs/images/tests.svg" alt="Local tests · Windows 76 · macOS 59"></a>
</p>
<p align="center"><a href="README.md">繁體中文</a>　·　<a href="README.en.md">English</a>　·　<strong>简体中文</strong></p>

## 下载 1.0.0

| 系统要求 | 下载 |
| --- | --- |
| **Windows 10（内部版本 19041 起）或 11 · x64** | [Windows 安装程序 (EXE)](https://github.com/kizaki-R/VGN-Studio/releases/download/v1.0.0/VGN-Studio-1.0.0-Windows-x64-Setup.exe) |
| **macOS 13 及以上 · Apple Silicon** | [安装包 (PKG)](https://github.com/kizaki-R/VGN-Studio/releases/download/v1.0.0/VGN-Studio-1.0.0-macOS-arm64.pkg) · [磁盘映像 (DMG)](https://github.com/kizaki-R/VGN-Studio/releases/download/v1.0.0/VGN-Studio-1.0.0-macOS-arm64.dmg) |

[校验文件 (SHA256.txt)](https://github.com/kizaki-R/VGN-Studio/releases/download/v1.0.0/SHA256.txt)　·　[版本说明](https://github.com/kizaki-R/VGN-Studio/releases/tag/v1.0.0)　·　[反馈问题](https://github.com/kizaki-R/VGN-Studio/issues)

> Windows 安装程序和 macOS PKG 未签名。Mac 应用采用 ad-hoc 签名，未经 Apple 公证。安装前请核对 SHA-256，若不一致请停止安装。

## 界面预览

<p align="center">
  <a href="docs/images/windows-zhCN.png"><img src="docs/images/windows-zhCN.png" width="55%" alt="Windows 设备概览、电量和六档 DPI 快捷按钮"></a>
  <a href="docs/images/macos-zhCN.png"><img src="docs/images/macos-zhCN.png" width="43.4%" alt="macOS 概览、回报率和常用设置"></a>
</p>
<p align="center"><em>两个平台的截图均使用示例数据，点击图片可查看原图。</em></p>

## 初次使用

**Windows**　运行 EXE，选择语言、桌面快捷方式和登录启动选项。程序仅为当前账户安装。默认情况下，关闭主窗口后，点击系统托盘中的蜻蜓图标即可打开快捷面板。

将鼠标移到设置旁的 **?**，或按 Tab 选中问号，即可查看说明和建议值。按 Esc 收起提示，不会更改鼠标设置。

<img src="docs/images/help-zhCN.png" width="310" alt="抬升高度说明与建议值">

**macOS**　任选一种安装方式。安装或更新时，打开 DMG 并运行 **Install VGN Studio**，按提示操作。也可以通过 PKG 使用 macOS 系统安装程序。如果系统请求“输入监控”权限，请先核实应用来源，再决定是否授权。

## 连接鼠标

要调整 DPI 或回报率，请将鼠标切到 **2.4 GHz** 模式并插入接收器，或连接 **USB 数据线**。移动鼠标唤醒设备。如果一直在等待连接，请先关闭其他正在配置鼠标的程序，再重新读取设置。

**蓝牙模式仅供查看。** 两个平台都能检查鼠标活动，电量由系统提供。在 Windows 上切换到蓝牙时，无需拔下接收器。Studio 会自动识别连接方式，在主窗口按 `Ctrl+Shift+H` 可查看电量。

## 常用操作

| 想做什么 | 在哪里调整 |
| --- | --- |
| 切换灵敏度 | 在 Windows 系统托盘或 Mac 菜单栏中选择 DPI 档位。切换后，屏幕上会显示数值和档位。 |
| 区分常用档位 | 在 DPI 页面调整每档数值和颜色，例如用不同颜色区分日常办公和游戏。 |
| 查看设备状态 | 在概览中查看电量和回报率。鼠标休眠后，程序会在后台重试连接。 |
| 切换语言 | 在界面中选择繁体中文、英文或简体中文，程序会记住你的选择。 |

只有通过型号核验的 **Dragonfly 3 Master** 才能写入设置。程序会在写入前备份设置，写入后回读核对。Windows 版暂不提供备份恢复和固件刷写。macOS 的固件功能仍处于实验阶段，仅做过离线测试，尚未验证真机刷写。

## 测试与许可

本地自动化测试通过 Windows 76 项、macOS 59 项。两个平台备份前都会核对两次完整读取的配置编号和设置页。真机验证范围见版本说明。

两个平台的 1.0.0 源代码均采用 [MIT](LICENSE) 许可证，版权归 Kizaki Works。macOS 0.3.2 保留[原 Freeware 许可](LICENSE-macOS-v0.3.2.txt)。第三方组件遵循各自的许可条款。

构建指南　[Windows](Windows/README.md) · [macOS](macOS/README.md)　·　[更新记录](CHANGELOG.md)

VGN Studio 由 Kizaki Works 独立开发，与 VGN 无隶属关系。VGN 和 Dragonfly 商标归各自权利人所有。
