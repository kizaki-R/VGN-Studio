# VGN Studio

**VGN Dragonfly 3 Master 的原生 macOS 控制中心** — 不用 Windows、不用 Chrome，Swift + IOKit HID 直接跟滑鼠溝通。

> 非 VGN 官方軟體，與 VGN 無關。VGN、Dragonfly 為其各自權利人的商標。

![VGN Studio 主畫面（總覽）](docs/screenshots/main.jpg)

## 下載安裝

到 **[Releases](https://github.com/kizaki-R/VGN-Studio/releases/latest)** 下載最新版：

| 檔案 | 說明 |
|---|---|
| `VGN-Studio-<版本>.dmg`（推薦） | 雙擊掛載 → 把 **VGN Studio** 拖進 **Applications** → 退出磁碟 |
| `VGN-Studio-<版本>.pkg` | 雙擊用 macOS「安裝器」自動裝到 `/Applications` |
| `VGN-Studio-<版本>-SHA256.txt` | 兩個安裝檔的 SHA-256 校驗值 |

- 系統需求：**Apple Silicon（arm64）**、macOS 13 以上。
- 安裝檔目前為 **ad-hoc 簽章、未經 Apple 公證**（免費發佈，未使用付費 Developer ID）。首次打開若出現「無法驗證開發者」：
  1. Finder 對 App **右鍵 → 打開 → 打開**（macOS 15 之後可到「系統設定 → 隱私權與安全性」按「仍要開啟」）。
  2. 若被下載隔離屬性擋住，可在終端機執行  
     `xattr -dr com.apple.quarantine "/Applications/VGN Studio.app"`
- **輸入監控權限**：第一次啟動時 App 會提示，請到「系統設定 → 隱私權與安全性 → **輸入監控**」開啟 **VGN Studio**；開好後切回 App 會自動重試，必要時按「重新啟動 App」。

## 功能亮點

### 懸浮 DPI 提示窗（HP Professor 1 同款）
- 按滑鼠實體 DPI 鍵或 App 內切換 DPI 時，在游標所在螢幕上方浮出 **340 × 122 pt** 深色圓角小卡：大字顯示目前 DPI，副標顯示第幾段／共幾段。
- **停留 1.5 秒 → 以 0.4 秒淡出 → 消失**（與 HP Professor 1 DPI 相同的時間設定）；連續切換會重新計時。
- 預設不佔畫面；另有「常駐釘住」開關給想一直看著數值的人。

### 五個標籤頁，一頁看完
`總覽`／`效能`／`DPI`／`進階`／`韌體` — 不用在一長條頁面裡捲來捲去，所有開關旁都有 **`?` 小圓提示**，用白話解釋功能與建議設定。

### 即時切換與自動重連
- **每 1 秒**輕量輪詢 DPI、回報率與電量，Mac 選單列與選單列面板、懸浮窗同步更新。
- 滑鼠休眠或接收器中斷後，背景每 **2 秒自動重連**，醒來就恢復，不需手動按「重新掃描」。
- 發生斷線再重連時，選單列面板維持固定尺寸，不會忽大忽小或留白。

### DPI 可從介面新增
- 最多 **8 段**（目前設定 6 段只是既有設定，不是上限）。
- 按 **`＋`** 新增一組並自動帶入合理 DPI 與顏色；也可 `－` 減少、或按鉛筆編輯 DPI 值與顏色。

### 繁體中文／简体中文／English
- 主視窗與選單列面板都能即時切換三種語言，並記住選擇。

### 韌體（Beta）
- 「韌體」分頁可選官方 `.bin`（拖放或檔案選擇），驗證檔頭 CRC、內嵌的正常模式／Boot 模式 VID/PID 與單／雙晶片資訊；**VID/PID 不符會鎖定禁止刷寫**，刷寫前需二次確認。
- 也可一鍵查詢 VGN 官方線上韌體 API 或開啟官方網頁 HUB。
- ⚠️ 韌體刷寫流程僅通過離線格式／封包單元測試，**尚未在真機上實際刷寫**。官方 HUB 亦建議接 USB 數據線升級；沒把握請使用官方工具。

## 螢幕截圖

| | |
|:--:|:--:|
| ![選單列面板](docs/screenshots/menubar.jpg) 選單列快捷面板（含 `?` 提示、語言切換） | ![懸浮 DPI 提示](docs/screenshots/hud.jpg) HP Professor 同款懸浮提示 |
| ![DPI 分頁](docs/screenshots/tab-2.jpg) DPI 分頁：段位卡片、`＋` 新增 | ![韌體分頁](docs/screenshots/tab-4.jpg) 韌體分頁：`.bin` 驗證與安全檢查 |
| ![English UI](docs/screenshots/en.jpg) English | ![简体中文 UI](docs/screenshots/zhhans.jpg) 简体中文 |

其他：[效能分頁](docs/screenshots/tab-1.jpg) · [進階分頁](docs/screenshots/tab-3.jpg) · [DPI 編輯視窗](docs/screenshots/dpi-sheet.jpg) · [離線自動重連畫面](docs/screenshots/offline.jpg)

## 支援裝置

- **完整寫入（已實機讀回驗證）**：VGN Dragonfly 3 Master（`CID=118`、`MID=43`、USB PID `4101`／`6661`、PAW3395、最高 36000 DPI）。
- 其他 VGN 滑鼠可讀取基本資訊，但目前**唯讀**（App 會顯示唯讀提示），避免未驗證的寫入。
- 藍牙模式不支援 HID 設定；建議使用 2.4G 接收器或有線連接。

## 授權

免費軟體，詳見 [LICENSE](LICENSE) 與 [CHANGELOG.md](CHANGELOG.md)。
