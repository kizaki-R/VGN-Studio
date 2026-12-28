# VGN Studio 的 macOS 安裝介面

從 macOS 原始碼根目錄執行下列指令，建置自訂安裝程式與系統安裝套件。

```sh
swift test
bash Scripts/package-macos-installer.sh
```

每次輸出到獨立的 `dist/checked-*`。版本號取自 `Resources/Info.plist`，macOS 校驗檔只涵蓋本次的 DMG 和 PKG。

- DMG 內開啟 **Install VGN Studio**。安裝程式只在使用者按下確認後寫入「應用程式」，不主動結束 App，也不要求輸入管理員密碼。更新時檢查版本、識別碼、安裝檔 SHA-256 與簽章，在同一磁碟區完成交換後把舊版移到垃圾桶。偏好設定不變。
- PKG 提供給需要管理員授權的安裝情境。由 macOS 內建安裝程式顯示品牌圖示、歡迎頁及完成頁。它使用系統的升級流程，沒有 DMG 的自訂交換與回收流程。
- 封裝時會掛載 DMG，執行 `Checks/Smoke.swift`。該測試只使用全新暫存目錄，以目錄搬移模擬垃圾桶。封裝流程也會展開 PKG、比對兩份 App、檢查簽章與安裝選項。

## 預覽

在 Mac 桌面工作階段執行以下指令。測試視窗使用模擬狀態，不會安裝或啟動 VGN Studio。

```sh
mkdir -p dist/preview.noindex
swiftc -target arm64-apple-macosx13 Scripts/MacInstaller/{Brand,Install,Setup,Checks/Preview}.swift -o dist/preview.noindex/preview
dist/preview.noindex/preview "$PWD/dist/preview.noindex"
```

預覽會分別拍攝繁體中文、英文與簡體中文畫面，檢查一般與緊湊視窗的 Command + 1、2、3 及 Return 鍵。使用者可按 Escape 取消，安裝過程中無法中斷交換。

如要檢查 PKG 內的歡迎頁與完成頁，請將套件路徑設為 `PKG`，再執行下列指令。這項檢查使用 AppKit 匯入 HTML，未執行系統安裝。

```sh
work=$(mktemp -d)
mkdir "$work/check.noindex"
pkgutil --expand-full "$PKG" "$work/check.noindex/expanded"
swiftc Scripts/MacInstaller/Checks/PackagePages.swift -o "$work/check.noindex/pages"
"$work/check.noindex/pages" "$work/check.noindex/expanded/Resources" "$work/check.noindex"
```

檢查結束後請移除本次產生的暫存目錄與解包副本。完整系統安裝、權限提示及 Gatekeeper 行為仍須在隔離環境驗證。
