<p align="center"><img src="docs/images/mark.png" width="84" height="84" alt="VGN Studio"></p>
<h1 align="center">VGN Studio</h1>
<p align="center"><strong>An unofficial control center for the VGN Dragonfly 3 Master</strong><br>Switch DPI and check your battery from the Windows system tray or the Mac menu bar.</p>
<p align="center">
  <a href="CHANGELOG.md"><img src="docs/images/version.svg" alt="v1.0.0"></a>
  <a href="Windows/README.md"><img src="docs/images/windows.svg" alt="Windows x64"></a>
  <a href="macOS/README.md"><img src="docs/images/macos.svg" alt="macOS arm64"></a>
  <a href="LICENSE"><img src="docs/images/license.svg" alt="Source license · MIT"></a>
  <a href="CHANGELOG.md"><img src="docs/images/tests.svg" alt="Local tests · Windows 76 · macOS 59"></a>
</p>
<p align="center"><a href="README.md">繁體中文</a>　·　<strong>English</strong>　·　<a href="README.zh-CN.md">简体中文</a></p>

## 1.0.0 source code

Source code is available for both platforms. The 1.0.0 installers have not been released yet. To build locally, follow the guide for your platform.

| System requirements | Build guide |
| --- | --- |
| **Windows 10 (build 19041+) or 11 · x64** | [Build for Windows](Windows/README.md) |
| **macOS 13+ · Apple Silicon** | [Build for macOS](macOS/README.md) |

[Report an issue](https://github.com/kizaki-R/VGN-Studio/issues)

## Preview

<p align="center">
  <a href="docs/images/windows-en.png"><img src="docs/images/windows-en.png" width="55%" alt="Windows dashboard with battery level and six DPI shortcuts"></a>
  <a href="docs/images/macos-en.png"><img src="docs/images/macos-en.png" width="43.4%" alt="macOS overview with polling rate and quick settings"></a>
</p>
<p align="center"><em>Both screens use sample data. Select an image to see it at full size.</em></p>

## Get started

**Windows** — Run the EXE and choose your language, desktop shortcut and sign-in preferences. Setup installs for the current account. By default, closing the main window keeps the app in the system tray. Click the dragonfly icon to open the quick panel.

Hover over a **?** next to a Windows setting or press Tab to focus it. Read the explanation and suggested starting value, then press Esc to dismiss. Opening help never applies a setting.

<img src="docs/images/help-en.png" width="310" alt="Lift-off distance help and recommendation">

**macOS** — Choose one installer. For installation or updates, open the DMG and run **Install VGN Studio**. Alternatively, use the PKG with the macOS system installer. If macOS requests Input Monitoring, verify the app’s source before granting access.

Connect the **2.4 GHz receiver or a USB data cable** and move the mouse to wake it. On Windows and Mac, Bluetooth provides connection status, activity checks and battery level when available. DPI and polling rate changes require the receiver or USB. Windows automatically detects Bluetooth even with the receiver plugged in. Press Ctrl+Shift+H in Studio to see the Bluetooth battery level. If the app is still waiting for a connection, close any other mouse configuration tool and try reading the settings again.

## Everyday controls

| Task | How |
| --- | --- |
| Switch sensitivity | Choose a DPI stage from the system tray or menu bar. The on-screen display shows the new value and stage. |
| Tell stages apart | Set values and colors on the DPI page. Try one color for work and another for gaming. |
| Check the mouse | The overview shows battery level and polling rate. The app retries the connection while the mouse sleeps. |
| Change language | Choose Traditional Chinese, English or Simplified Chinese. The app remembers your choice. |

The app writes settings only to a verified **Dragonfly 3 Master**. It backs up the settings before writing and reads them back to verify the change. Windows does not yet offer backup restoration or firmware flashing. The experimental Mac firmware tool has only been tested offline. Flashing on hardware remains unverified.

## Tests and licensing

Local automated tests passed on Windows (76) and macOS (59). Both apps compare two complete settings pages and profile IDs before saving a backup. Automated tests do not cover every hardware or installation scenario.

Source code for both 1.0.0 apps is available under [MIT](LICENSE), © Kizaki Works. macOS 0.3.2 retains its [Freeware license](LICENSE-macOS-v0.3.2.txt). Third-party components retain their respective licenses.

Build guides　[Windows](Windows/README.md) · [macOS](macOS/README.md)　·　[Changelog](CHANGELOG.md)

Kizaki Works develops VGN Studio independently of VGN. VGN and Dragonfly are trademarks of their respective owners.
