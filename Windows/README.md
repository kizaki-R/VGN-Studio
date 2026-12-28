# VGN Studio for Windows 1.0.0

Dragonfly 3 Master 的非官方 Windows x64 設定工具。使用 .NET 10、WPF 與 Windows HID，支援 USB 或 2.4 GHz 接收器。安裝視窗、主程式、系統匣與 DPI 提示支援繁體中文、簡體中文和英文。

## 安裝與操作

- 接收器可保持插入。Studio 優先選擇通過完整讀取的 USB 有線滑鼠，再檢查 Windows 已連線且型號相符的藍牙滑鼠，最後才查詢 2.4 GHz 接收器。無須拔插或重新啟動。
- 藍牙模式僅提供唯讀狀態。主視窗和系統匣顯示 Windows 提供的電量，無資料時顯示「—」。在主視窗按 Ctrl+Shift+H 顯示電量浮窗。DPI、回報率與備份功能需切換到 2.4 GHz 或 USB。
- 在總覽按「開始檢查」，最多 60 秒內只計算這支藍牙滑鼠的移動和按鍵／滾輪訊號，不儲存座標。切換分頁、離開視窗、斷線或按下停止即結束。訊號數不代表實際點擊次數或 DPI。

- 把滑鼠移到問號或用 Tab 選取，即可查看設定說明與建議值。按 Esc 收起。

- 安裝時選擇的語言會沿用到程式。主視窗和快捷面板都能即時切換，無須重啟。
- 開啟 `VGN-Studio-1.0.0-Windows-x64-Setup.exe`。在同一頁選擇桌面捷徑和登入啟動，也可檢視 MIT 授權。若舊版仍在執行，右鍵點選系統匣的蜻蜓圖示，選「結束 VGN Studio」。先等待任何正在進行的設定寫入完成。
- 安裝只套用到目前帳戶。從開始功能表開啟主視窗。單擊系統匣圖示可開啟快捷面板。關閉主視窗預設保留背景程式，可在「應用程式」調整。
- 你可以切換 DPI、修改 X/Y 數值及顏色、調整回報率、抬升高度與感測器選項。寫入前會比對兩次完整讀取的設定檔編號與設定頁，確認一致才備份，寫入後讀回確認。休眠時可移動滑鼠喚醒裝置，程式會自動重連。
- 重新執行新版安裝程式即可升級。從 Windows「已安裝的應用程式」解除安裝。預設保留個人偏好與滑鼠備份。

## 從原始碼建置

使用 Windows x64、.NET 10 SDK、PowerShell 7、Windows 內建的 .NET Framework 4.8（WPF）和 Inno Setup 6.7.3。在 repo 根目錄執行下列命令。測試預設使用 macOS 目錄下的共用合成樣本，獨立複製 Windows 目錄時改用內建合成資料，無需接上裝置。

```powershell
dotnet run --project Windows/Tests -c Release
dotnet build Windows/App -c Release
pwsh -File Windows/Installer/Build.ps1
```

安裝程式與 SHA-256 會輸出至 `Windows/bin/Setup/`。若編譯器不在預設目錄，可透過 `-Compiler` 指定 ISCC.exe。首次封裝會下載並核對固定版本的繁體中文與簡體中文語言檔。正式提供的 Windows 版本僅有安裝版。

若要對已連線的支援型號執行唯讀測試，使用 `dotnet run --project Windows/Tests -c Release -- --read-only`。若滑鼠在休眠中，移動滑鼠後重試。實體裝置操作請先確認機型及備份，Windows 版沒有韌體刷寫功能。

## 授權

此目錄內的 VGN Studio Windows 原始碼及本版安裝程式中的 VGN Studio Windows 應用程式採 [MIT](LICENSE)。重新散布時保留授權文字與著作權聲明。隨附的 .NET 元件、安裝工具及第三方元件依各自授權。舊版 macOS 軟體維持原有授權。

安裝視窗由 `Window.xaml` 和 `Setup.cs` 實作。`Build.ps1` 將安裝引擎封裝到單一 Setup 檔。更新沿用既有安裝識別碼，安裝中不強制關閉應用程式。
