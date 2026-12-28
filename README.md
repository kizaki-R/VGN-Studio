<p align="center"><img src="docs/images/mark.png" width="84" height="84" alt="VGN Studio"></p>
<h1 align="center">VGN Studio</h1>
<p align="center"><strong>VGN Dragonfly 3 Master 的非官方控制中心</strong><br>從系統匣或選單列切換 DPI、查看電量，不必離開手上的工作。</p>
<p align="center">
  <a href="CHANGELOG.md"><img src="docs/images/version.svg" alt="v1.0.0"></a>
  <a href="Windows/README.md"><img src="docs/images/windows.svg" alt="Windows x64"></a>
  <a href="macOS/README.md"><img src="docs/images/macos.svg" alt="macOS arm64"></a>
  <a href="LICENSE"><img src="docs/images/license.svg" alt="Source license · MIT"></a>
  <a href="CHANGELOG.md"><img src="docs/images/tests.svg" alt="Local tests · Windows 76 · macOS 59"></a>
</p>
<p align="center"><strong>繁體中文</strong>　·　<a href="README.en.md">English</a>　·　<a href="README.zh-CN.md">简体中文</a></p>

## 1.0.0 原始碼

雙平台原始碼已開放。1.0.0 安裝檔尚未發布，目前可依下列指南自行建置。

| 系統需求 | 建置指南 |
| --- | --- |
| **Windows 10（組建 19041 起）或 11 · x64** | [Windows 建置指南](Windows/README.md) |
| **macOS 13 以上 · Apple Silicon** | [macOS 建置指南](macOS/README.md) |

[回報問題](https://github.com/kizaki-R/VGN-Studio/issues)

## 介面預覽

<p align="center">
  <a href="docs/images/windows-zhTW.png"><img src="docs/images/windows-zhTW.png" width="55%" alt="Windows 裝置總覽、電量和六段 DPI 快捷鍵"></a>
  <a href="docs/images/macos-zhTW.png"><img src="docs/images/macos-zhTW.png" width="43.4%" alt="macOS 總覽、回報率和常用設定"></a>
</p>
<p align="center"><em>兩邊的畫面都使用範例資料。點選圖片可看完整尺寸。</em></p>

## 第一次使用

**Windows**　執行 EXE，選擇語言、桌面捷徑和登入啟動。安裝只套用到目前帳戶。關閉主視窗後，預設仍可點一下系統匣的蜻蜓圖示開啟快捷面板。

把滑鼠移到設定旁的 **?**，或按 Tab 移到問號，即可看到白話說明與建議值。按 Esc 收起提示，不會改變滑鼠設定。

<img src="docs/images/help-zhTW.png" width="310" alt="抬升高度說明與建議值">

**macOS**　兩種安裝方式擇一即可。一般安裝或更新請開啟 DMG 中的 **Install VGN Studio**，依照畫面指示操作。也可以選擇 PKG，透過 macOS 系統安裝程式安裝。若系統要求「輸入監控」權限，請先確認程式來源，再決定是否授權。

接上 **2.4 GHz 接收器或 USB 傳輸線**，移動滑鼠喚醒裝置。Windows 和 Mac 在藍牙模式下可以查看連線狀態、系統提供的電量及滑鼠活動，無法調整 DPI 或回報率。使用 Windows 時，接收器可以保持插著。Studio 會自動辨識連線方式。在主視窗按 Ctrl+Shift+H 可顯示藍牙電量。若畫面仍顯示等待連線，請先關閉其他正在設定滑鼠的程式，再重新讀取。

## 常用操作

| 想做什麼 | 在哪裡調整 |
| --- | --- |
| 切換靈敏度 | 從 Windows 系統匣或 Mac 選單列選擇 DPI 段位。切換後可在螢幕上看到數值和段位提示。 |
| 分辨常用段位 | 在 DPI 頁面調整各段數值與顏色，例如把日常工作和遊戲分成兩種顏色。 |
| 查看裝置狀態 | 在總覽查看電量和回報率。滑鼠休眠後，程式會在背景重試連線。 |
| 切換語言 | 在介面選擇繁體中文、英文或簡體中文，程式會記住選擇。 |

設定寫入僅限通過型號核對的 **Dragonfly 3 Master**。程式會先備份設定，寫入後再讀回比對。Windows 版尚未提供備份還原與韌體刷寫。macOS 的韌體功能仍屬實驗性質，僅做過離線測試，尚未完成實機刷寫驗證。

## 版本與授權

本機自動測試通過 Windows 76 項、macOS 59 項。兩端在備份前都會比對兩次完整讀取的設定檔編號與設定頁。自動測試未涵蓋所有實機連線與安裝情境。

雙平台 1.0.0 原始碼採 [MIT](LICENSE)，著作權歸 Kizaki Works。macOS 0.3.2 保留[原 Freeware 授權](LICENSE-macOS-v0.3.2.txt)。第三方元件依各自授權。

建置指南　[Windows](Windows/README.md) · [macOS](macOS/README.md)　·　[更新紀錄](CHANGELOG.md)

VGN Studio 由 Kizaki Works 獨立開發，與 VGN 無隸屬關係。VGN 與 Dragonfly 商標屬各自權利人。
