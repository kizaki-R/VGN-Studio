import Foundation

enum AppLanguage: String, CaseIterable, Identifiable {
    case zhHant = "zh-Hant"
    case zhHans = "zh-Hans"
    case en = "en"

    var id: String { rawValue }

    var shortName: String {
        switch self {
        case .zhHant: return "繁體"
        case .zhHans: return "简体"
        case .en: return "EN"
        }
    }

    var fullName: String {
        switch self {
        case .zhHant: return "繁體中文"
        case .zhHans: return "简体中文"
        case .en: return "English"
        }
    }

    static var stored: AppLanguage {
        get {
            guard let raw = UserDefaults.standard.string(forKey: "VGNStudio.language") else { return .zhHant }
            return AppLanguage(rawValue: raw) ?? .zhHant
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "VGNStudio.language") }
    }
}

enum L10n {
    static func text(_ key: String, lang: AppLanguage) -> String {
        if let entry = table[key], let value = entry[lang.rawValue] {
            return value
        }
        return table[key]?["en"] ?? key
    }

    static func format(_ key: String, lang: AppLanguage, _ args: CVarArg...) -> String {
        String(format: text(key, lang: lang), arguments: args)
    }

    // swiftformat:disable all
    static let table: [String: [String: String]] = [
        "receiverMissing": ["zh-Hant": "找不到 USB 接收器", "zh-Hans": "找不到 USB 接收器", "en": "USB receiver not found"],
        "receiverHint": ["zh-Hant": "請插入 2.4G 接收器或接上 USB 傳輸線。", "zh-Hans": "请插入 2.4G 接收器或接上 USB 传输线。", "en": "Connect the receiver or use a USB data cable."],
        "bluetoothOnly": ["zh-Hant": "藍牙已連線", "zh-Hans": "蓝牙已连接", "en": "Bluetooth connected"],
        "bluetoothHint": ["zh-Hant": "如需讀取或調整 DPI、回報率等設定，請切換至 2.4G 並插入接收器，或接上 USB 傳輸線。", "zh-Hans": "如需读取或调整 DPI、回报率等设置，请切换至 2.4G 并插入接收器，或接上 USB 数据线。", "en": "To read or change DPI, polling rate and other settings, use the 2.4G receiver or a USB data cable."],
        "btMonitor": ["zh-Hant": "藍牙狀態與電量", "zh-Hans": "蓝牙状态与电量", "en": "Bluetooth status and battery"],
        "btBatteryInfo": ["zh-Hant": "選單列顯示 macOS 回報的滑鼠電量。在 App 內按 ⇧⌘H 可查看電量提示。", "zh-Hans": "菜单栏显示 macOS 报告的鼠标电量。在 App 内按 ⇧⌘H 可查看电量提示。", "en": "The menu bar shows the mouse battery reported by macOS. Press ⇧⌘H in the app for a battery popup."],
        "btNoBattery": ["zh-Hant": "macOS 目前未提供這支滑鼠的電量。", "zh-Hans": "macOS 目前未提供这只鼠标的电量。", "en": "Battery information for this mouse is currently unavailable."],
        "btSettings": ["zh-Hant": "滑鼠設定", "zh-Hans": "鼠标设置", "en": "Mouse settings"],
        "btFooter": ["zh-Hant": "切換至 2.4G 或 USB 後會自動讀取設定", "zh-Hans": "切换至 2.4G 或 USB 后会自动读取设置", "en": "Settings load automatically on 2.4G or USB"],
        "btTestTitle": ["zh-Hant": "DPI 按鍵訊號測試", "zh-Hans": "DPI 按键信号测试", "en": "DPI button signal test"],
        "btTestInfo": ["zh-Hant": "藍牙模式尚無法顯示 DPI 段位。開始後先移動滑鼠，再靜止按 DPI 鍵。測試只統計滑鼠訊號，不記錄按鍵內容或位置。", "zh-Hans": "蓝牙模式暂时无法显示 DPI 档位。开始后先移动鼠标，再静止按 DPI 键。测试只统计鼠标信号，不记录按键内容或位置。", "en": "DPI stages are unavailable over Bluetooth. Start the test, move the mouse, then hold it still and press DPI. Only report counts are kept, never key values or positions."],
        "btStart": ["zh-Hant": "開始 60 秒測試", "zh-Hans": "开始 60 秒测试", "en": "Start 60-second test"],
        "btStop": ["zh-Hant": "停止測試（剩 %d 秒）", "zh-Hans": "停止测试（剩 %d 秒）", "en": "Stop test (%d s left)"],
        "btCounts": ["zh-Hant": "移動 %d  ·  按鍵與滾輪 %d  ·  空白報告 %d  ·  其他 %d", "zh-Hans": "移动 %d  ·  按键与滚轮 %d  ·  空白报告 %d  ·  其他 %d", "en": "Motion %d  ·  Buttons and scroll %d  ·  Empty %d  ·  Other %d"],
        "btTestFailed": ["zh-Hant": "無法讀取訊號，請確認藍牙連線及輸入監控權限。", "zh-Hans": "无法读取信号，请确认蓝牙连接及输入监控权限。", "en": "Check Bluetooth connectivity and Input Monitoring access."],
        "waitingForMouse": ["zh-Hant": "等待滑鼠", "zh-Hans": "等待鼠标", "en": "Waiting for mouse"],
        "checkingLink": ["zh-Hant": "確認設定連線中", "zh-Hans": "正在确认设置连接", "en": "Checking settings link"],
        "settingsPaused": ["zh-Hant": "設定暫停", "zh-Hans": "设置暂停", "en": "Settings paused"],
        "pointerWorking": ["zh-Hant": "已收到滑鼠輸入，正在重新讀取設定", "zh-Hans": "已收到鼠标输入，正在重新读取设置", "en": "Mouse input detected, refreshing settings"],
        "refreshSettingsHint": ["zh-Hant": "讀取成功後會自動恢復編輯。", "zh-Hans": "读取成功后会自动恢复编辑。", "en": "Editing resumes once settings are verified."],
        "settingsUpdated": ["zh-Hant": "設定已重新讀取", "zh-Hans": "设置已重新读取", "en": "Settings refreshed"],
        "mouseSleeping": ["zh-Hant": "接收器在線，正在等待滑鼠回應", "zh-Hans": "接收器在线，正在等待鼠标响应", "en": "Receiver connected, waiting for mouse"],
        "wakeHint": ["zh-Hant": "請移動滑鼠或確認已切換至 2.4G 模式。", "zh-Hans": "请移动滑鼠或确认已切换至 2.4G 模式。", "en": "Move the mouse and check that it is in 2.4G mode."],
        "linkInterrupted": ["zh-Hant": "裝置通訊中斷", "zh-Hans": "装置通讯中断", "en": "Connection interrupted"],
        "retryHint": ["zh-Hant": "正在重試讀取。若持續失敗，請重新插拔 USB 裝置。", "zh-Hans": "正在重试读取。若持续失败，请重新插拔 USB 装置。", "en": "Retrying the read. Reconnect the USB device if this persists."],
        "cachedReading": ["zh-Hant": "顯示上次讀值，暫停編輯", "zh-Hans": "显示上次读值，暂停编辑", "en": "Last known values · Editing paused"],
        "firmwareRequiresCable": ["zh-Hant": "僅限 USB 有線模式。請用傳輸線直接連接滑鼠。", "zh-Hans": "仅限 USB 有线模式。请用传输线直接连接滑鼠。", "en": "Firmware updates require a direct wired USB connection."],
        "colorHex": ["zh-Hant": "段位顏色十六進位值", "zh-Hans": "段位颜色十六进位值", "en": "Stage color hex value"],
        "invalidHex": ["zh-Hant": "請輸入六位十六進位色碼", "zh-Hans": "请输入六位十六进位色码", "en": "Use six hex digits"],
        "backupNow": ["zh-Hant": "備份目前設定", "zh-Hans": "备份目前设定", "en": "Back up settings"],
        "writeNotConfirmed": ["zh-Hant": "無法確認寫入，已重新讀取設定", "zh-Hans": "未能确认写入，已重新读取设置", "en": "Write not confirmed. Settings reloaded."],
        "backupRetry": ["zh-Hant": "設定已重新讀取，上次備份未完成。請重新備份。", "zh-Hans": "设置已重新读取，上次备份未完成。请重新备份。", "en": "Settings refreshed. The last backup failed. Please retry."],
        "backupSaved": ["zh-Hant": "已讀取並備份完整設定", "zh-Hans": "已读取并备份完整设定", "en": "Full settings backup saved"],
        "appSubtitle": ["zh-Hant": "標籤分頁一頁看完 · 系統列與懸浮窗即時同步", "zh-Hans": "标签分页一页看完 · 系统栏与悬浮窗即时同步", "en": "Tabbed overview · Menu bar & floating HUD live sync"],
        "tabOverview": ["zh-Hant": "總覽", "zh-Hans": "总览", "en": "Overview"],
        "tabPerf": ["zh-Hant": "效能", "zh-Hans": "性能", "en": "Performance"],
        "tabDPI": ["zh-Hant": "DPI", "zh-Hans": "DPI", "en": "DPI"],
        "tabAdvanced": ["zh-Hant": "進階", "zh-Hans": "进阶", "en": "Advanced"],
        "tabFirmware": ["zh-Hant": "韌體", "zh-Hans": "固件", "en": "Firmware"],
        "hudBtn": ["zh-Hant": "預覽懸浮窗", "zh-Hans": "预览悬浮窗", "en": "Preview HUD"],
        "hudPinShort": ["zh-Hant": "釘住懸浮", "zh-Hans": "钉住悬浮", "en": "Pin HUD"],
        "rescan": ["zh-Hant": "重新掃描", "zh-Hans": "重新扫描", "en": "Rescan"],
        "connected": ["zh-Hant": "已連線", "zh-Hans": "已连接", "en": "Connected"],
        "offline": ["zh-Hant": "自動重連中", "zh-Hans": "自动重连中", "en": "Reconnecting"],
        "readingState": ["zh-Hant": "讀取中", "zh-Hans": "读取中", "en": "Reading"],
        "notConnected": ["zh-Hant": "未連線", "zh-Hans": "未连接", "en": "Not connected"],
        "statusMonitor": ["zh-Hant": "即時監控中", "zh-Hans": "即时监控中", "en": "Live monitoring"],
        "statusReconnecting": ["zh-Hant": "連線中斷，自動重連中…（喚醒滑鼠即可）", "zh-Hans": "连接中断，自动重连中…（唤醒鼠标即可）", "en": "Connection lost, auto-reconnecting… (wake the mouse)"],
        "statusAutoReconnected": ["zh-Hant": "已自動重新連線", "zh-Hans": "已自动重新连接", "en": "Auto-reconnected"],
        "statusConnectedAt": ["zh-Hant": "已連線 · 讀取於 %@", "zh-Hans": "已连接 · 读取于 %@", "en": "Connected · read at %@"],

        // Hero
        "kpiCurrentDPI": ["zh-Hant": "目前 DPI", "zh-Hans": "当前 DPI", "en": "Current DPI"],
        "kpiRate": ["zh-Hant": "回報率", "zh-Hans": "回报率", "en": "Polling Rate"],
        "kpiLOD": ["zh-Hant": "LOD 高度", "zh-Hans": "LOD 高度", "en": "LOD"],
        "kpiBattery": ["zh-Hant": "電量", "zh-Hans": "电量", "en": "Battery"],
        "stageNum": ["zh-Hant": "第 %d 段", "zh-Hans": "第 %d 档", "en": "Stage %d"],
        "quickSwitch": ["zh-Hant": "快速切換", "zh-Hans": "快速切换", "en": "Quick switch"],
        "tapToSwitch": ["zh-Hant": "點一下直接切換", "zh-Hans": "点一下直接切换", "en": "Tap to switch"],
        "charging": ["zh-Hant": "充電中", "zh-Hans": "充电中", "en": "Charging"],
        "notCharging": ["zh-Hant": "未充電", "zh-Hans": "未充电", "en": "Not charging"],
        "lodDesc": ["zh-Hant": "離地靜默距離", "zh-Hans": "离地静默距离", "en": "Lift-off distance"],
        "maxRateHz": ["zh-Hant": "最高 %d Hz", "zh-Hans": "最高 %d Hz", "en": "Up to %d Hz"],

        // Overview toggles & HUD card
        "commonToggles": ["zh-Hant": "常用開關", "zh-Hans": "常用开关", "en": "Quick Switches"],
        "hintTipOverview": ["zh-Hant": "點旁邊的 ? 小圓點，會告訴你這個開關到底在做什麼。", "zh-Hans": "点旁边的 ? 小圆点，会告诉你这个开关到底在做什么。", "en": "Tap the ? circle next to any switch for a plain-language explanation."],
        "toggleMS": ["zh-Hant": "Motion Sync", "zh-Hans": "Motion Sync", "en": "Motion Sync"],
        "subMS": ["zh-Hant": "感應器與無線傳輸同步", "zh-Hans": "传感器与无线传输同步", "en": "Sync sensor & wireless timing"],
        "toggleAngle": ["zh-Hant": "直線修正", "zh-Hans": "直线修正", "en": "Angle Correction"],
        "toggleRipple": ["zh-Hant": "波紋抑制", "zh-Hans": "波纹抑制", "en": "Ripple Control"],
        "toggleFPS": ["zh-Hant": "FPS 20K", "zh-Hans": "FPS 20K", "en": "FPS 20K"],
        "subFPS": ["zh-Hant": "高幀率感測模式", "zh-Hans": "高帧率传感模式", "en": "High-frame-rate sensor mode"],
        "hudCard": ["zh-Hant": "螢幕懸浮提示窗（HP 同款風格）", "zh-Hans": "屏幕悬浮提示窗（HP 同款风格）", "en": "Floating DPI Popup (HP style)"],
        "hudPinTitle": ["zh-Hant": "常駐釘住不消失", "zh-Hans": "常驻钉住不消失", "en": "Pin HUD (stay open)"],
        "hudPinSub": ["zh-Hant": "開啟後懸浮窗不會自動消失；一般建議關著", "zh-Hans": "开启后悬浮窗不会自动消失；一般建议关着", "en": "Keeps the popup open instead of fading out"],
        "hudAutoTitle": ["zh-Hant": "切換 DPI 時自動浮出", "zh-Hans": "切换 DPI 时自动浮出", "en": "Auto popup on DPI change"],
        "hudAutoSub": ["zh-Hant": "跟 HP Professor 一樣：停留 1.5 秒後用 0.4 秒淡出消失", "zh-Hans": "跟 HP Professor 一样：停留 1.5 秒后用 0.4 秒淡出消失", "en": "Like HP Professor: holds 1.5s, fades out over 0.4s"],
        "hudPreviewBtn": ["zh-Hant": "立即預覽一次", "zh-Hans": "立即预览一次", "en": "Preview popup now"],

        // Performance tab
        "cardRateLOD": ["zh-Hant": "回報與感應距離", "zh-Hans": "回报与感应距离", "en": "Rate & Lift-off"],
        "rateLabel": ["zh-Hant": "回報率", "zh-Hans": "回报率", "en": "Polling rate"],
        "lodLabel": ["zh-Hant": "LOD 抬升高度", "zh-Hans": "LOD 抬升高度", "en": "LOD height"],
        "sleepLabel": ["zh-Hant": "休眠時間", "zh-Hans": "休眠时间", "en": "Sleep timer"],
        "sensorSwitches": ["zh-Hant": "感應器開關", "zh-Hans": "传感器开关", "en": "Sensor Switches"],
        "subSyncShort": ["zh-Hant": "同步感應器與傳輸節奏", "zh-Hans": "同步传感器与传输节奏", "en": "Sync sensor & transport timing"],
        "subFPSPower": ["zh-Hant": "高幀率模式（較耗電）", "zh-Hans": "高帧率模式（较耗电）", "en": "High FPS mode (uses more power)"],
        "currentReadout": ["zh-Hant": "目前硬體讀數", "zh-Hans": "当前硬件读数", "en": "Hardware Readout"],
        "debounceLabel": ["zh-Hant": "按鍵去抖 %d ms", "zh-Hans": "按键去抖 %d ms", "en": "Debounce %d ms"],
        "motionAngleSummary": ["zh-Hant": "Motion Sync: %@ · 直線修正: %@", "zh-Hans": "Motion Sync: %@ · 直线修正: %@", "en": "Motion Sync: %@ · Angle: %@"],

        // DPI tab
        "cardDPISegments": ["zh-Hant": "DPI 段位（最多 8 組）", "zh-Hans": "DPI 段位（最多 8 组）", "en": "DPI Stages (up to 8)"],
        "enabledStages": ["zh-Hant": "啟用段數", "zh-Hans": "启用段数", "en": "Enabled stages"],
        "stagesUnit": ["zh-Hant": "%d 段", "zh-Hans": "%d 段", "en": "%d stages"],
        "currentStage": ["zh-Hant": "目前使用", "zh-Hans": "当前使用", "en": "Active stage"],
        "stageOption": ["zh-Hant": "第 %d 段", "zh-Hans": "第 %d 档", "en": "Stage %d"],
        "dpiHintSide": ["zh-Hant": "點「新增」加到最多 8 組；點「編輯」改數值或顏色", "zh-Hans": "点「新增」加到最多 8 组；点「编辑」改数值或颜色", "en": "Use Add to grow up to 8 stages; Edit to change value/color"],
        "addStageBtn": ["zh-Hant": "＋ 新增一組", "zh-Hans": "＋ 新增一组", "en": "+ Add stage"],
        "removeStageBtn": ["zh-Hant": "－ 減少一組", "zh-Hans": "－ 减少一组", "en": "− Remove"],
        "switchToStage": ["zh-Hant": "切換到此段", "zh-Hans": "切换到此段", "en": "Switch"],
        "currentUsing": ["zh-Hant": "目前使用", "zh-Hans": "当前使用", "en": "In use"],
        "inUsePill": ["zh-Hant": "使用中", "zh-Hans": "使用中", "en": "Active"],

        // Advanced tab
        "cardAngle": ["zh-Hant": "角度補償", "zh-Hans": "角度补偿", "en": "Angle Compensation"],
        "angleTuneVal": ["zh-Hant": "Angle Tune 微調值", "zh-Hans": "Angle Tune 微调值", "en": "Angle Tune value"],
        "angleTuneEnableTitle": ["zh-Hant": "啟用角度微調", "zh-Hans": "启用角度微调", "en": "Enable angle tune"],
        "angleTuneEnableSub": ["zh-Hant": "把上面的角度設定套用到滑鼠", "zh-Hans": "把上面的角度设定应用到鼠标", "en": "Apply the angle value to the mouse"],
        "cardDeviceInfo": ["zh-Hant": "裝置資訊", "zh-Hans": "设备信息", "en": "Device Info"],
        "lblModel": ["zh-Hant": "型號", "zh-Hans": "型号", "en": "Model"],
        "lblConnection": ["zh-Hant": "連線", "zh-Hans": "连接", "en": "Connection"],
        "lblFw": ["zh-Hant": "裝置韌體", "zh-Hans": "设备固件", "en": "Firmware"],
        "lblDongleFw": ["zh-Hant": "接收器韌體", "zh-Hans": "接收器固件", "en": "Receiver FW"],
        "lblMaxDPI": ["zh-Hant": "感測器上限", "zh-Hans": "传感器上限", "en": "Max DPI"],
        "lastBackup": ["zh-Hant": "最近一次備份", "zh-Hans": "最近一次备份", "en": "Last backup"],
        "noBackupYet": ["zh-Hant": "尚未在本 App 手動寫入（CLI 寫入也會自動備份）", "zh-Hans": "尚未在本 App 手动写入（CLI 写入也会自动备份）", "en": "No writes from this app yet (CLI writes also auto-backup)"],
        "showInFinder": ["zh-Hant": "在 Finder 顯示備份", "zh-Hans": "在 Finder 显示备份", "en": "Reveal backup in Finder"],

        // Menu bar panel
        "sleepShort": ["zh-Hant": "滑鼠休眠", "zh-Hans": "鼠标休眠", "en": "Sleeping"],
        "batteryLabel": ["zh-Hant": "電量 %d%%", "zh-Hans": "电量 %d%%", "en": "Battery %d%%"],
        "menuMouseSleep": ["zh-Hant": "滑鼠在休眠，自動重連中…", "zh-Hans": "鼠标在休眠，自动重连中…", "en": "Mouse is asleep, auto-reconnecting…"],
        "retryShort": ["zh-Hant": "重試", "zh-Hans": "重试", "en": "Retry"],
        "menuLoading": ["zh-Hant": "正在讀取滑鼠設定…", "zh-Hans": "正在读取鼠标设定…", "en": "Reading mouse settings…"],
        "menuNotConnected": ["zh-Hant": "滑鼠休眠或未連線", "zh-Hans": "鼠标休眠或未连接", "en": "Mouse sleeping or disconnected"],
        "menuAutoHint": ["zh-Hant": "動一下滑鼠就會自動重連（正在背景監控）", "zh-Hans": "动一下鼠标就会自动重连（正在背景监控）", "en": "Move the mouse to auto-reconnect (monitoring in background)"],
        "menuAutoScan": ["zh-Hant": "自動重連中…", "zh-Hans": "自动重连中…", "en": "Auto-reconnecting…"],
        "menuRateLabel": ["zh-Hant": "回報率 (Hz)", "zh-Hans": "回报率 (Hz)", "en": "Polling rate (Hz)"],
        "menuLODLabel": ["zh-Hant": "LOD 高度", "zh-Hans": "LOD 高度", "en": "LOD height"],
        "menuAngleTitle": ["zh-Hant": "直線修正", "zh-Hans": "直线修正", "en": "Angle Correction"],
        "hudPinMenu": ["zh-Hant": "釘住懸浮窗", "zh-Hans": "钉住悬浮窗", "en": "Pin HUD open"],
        "hudAutoMenu": ["zh-Hant": "切 DPI 自動浮出", "zh-Hans": "切 DPI 自动浮出", "en": "Auto popup on DPI"],
        "openFullSettings": ["zh-Hant": "開啟完整設定", "zh-Hans": "开启完整设定", "en": "Open Full Settings"],

        // Offline / Permission
        "offlineTitle": ["zh-Hant": "滑鼠在睡覺或連線中斷", "zh-Hans": "鼠标在睡觉或连接中断", "en": "Mouse sleeping or disconnected"],
        "offlineBody": ["zh-Hant": "不用再手動按重新連線：系統會在背景自動重連。\n你只需動一下滑鼠或確認 2.4G 接收器插好。", "zh-Hans": "不用再手动按重新连接：系统会在后台自动重连。\n你只需动一下鼠标或确认 2.4G 接收器插好。", "en": "No manual reconnect needed — background auto-reconnect is active.\nJust move the mouse or check the 2.4G receiver."],
        "permBannerTitle": ["zh-Hant": "需要「輸入監控」權限才能連接滑鼠", "zh-Hans": "需要「输入监控」权限才能连接鼠标", "en": "Input Monitoring permission required"],
        "permBannerBody": ["zh-Hant": "macOS 對單獨開啟的 App 會要求這項權限。請開啟 VGN Studio 的「輸入監控」開關；若系統要求重開 App，直接按「重新啟動 App」即可。", "zh-Hans": "macOS 对单独打开的 App 会要求这项权限。请开启 VGN Studio 的「输入监控」开关；若系统要求重开 App，直接按「重新启动 App」即可。", "en": "macOS requires Input Monitoring for standalone apps. Enable VGN Studio in System Settings, then use Restart App if macOS asks."],
        "permOpenBtn": ["zh-Hant": "開啟輸入監控設定", "zh-Hans": "开启输入监控设定", "en": "Open Input Monitoring"],
        "permRestartBtn": ["zh-Hant": "重新啟動 App", "zh-Hans": "重新启动 App", "en": "Restart App"],
        "permNeedBanner": ["zh-Hant": "需要輸入監控權限", "zh-Hans": "需要输入监控权限", "en": "Needs Input Monitoring"],
        "permNeedStatus": ["zh-Hant": "需要輸入監控權限", "zh-Hans": "需要输入监控权限", "en": "Needs permission"],
        "permOpenShort": ["zh-Hant": "開啟設定", "zh-Hans": "开启设定", "en": "Open Settings"],

        // HUD subtitle (exact HP strings)
        "hudSubtitleFmt": ["zh-Hant": "第 %d / %d 段", "zh-Hans": "第 %d / %d 档", "en": "Level %d / %d"],

        // DPI edit sheet
        "editDPITitle": ["zh-Hant": "編輯 DPI 第 %d 段", "zh-Hans": "编辑 DPI 第 %d 档", "en": "Edit DPI Stage %d"],
        "editDPISub": ["zh-Hant": "X 與 Y 會套用相同數值。儲存前會自動備份，寫入後逐 byte 讀回驗證。", "zh-Hans": "X 与 Y 会套用相同数值。保存前会自动备份，写入后逐 byte 读回验证。", "en": "X and Y share the value. Auto-backup before writing; verified by byte-by-byte read-back."],
        "dpiValueLabel": ["zh-Hant": "DPI 數值", "zh-Hans": "DPI 数值", "en": "DPI value"],
        "dpiErrNotInt": ["zh-Hant": "請輸入整數 DPI 值。", "zh-Hans": "请输入整数 DPI 值。", "en": "Enter an integer DPI value."],
        "dpiOkExact": ["zh-Hant": "此數值可用這個感測器的 4-byte 編碼精確表示。", "zh-Hans": "此数值可用这个传感器的 4-byte 编码精确表示。", "en": "Exactly representable by this sensor's 4-byte encoding."],
        "dpiErrUnrep": ["zh-Hant": "%d 無法精確表示。改用有效的步進值（50–26050 每 50；26100–36000 每 100）。", "zh-Hans": "%d 无法精确表示。改用有效的步进值（50–26050 每 50；26100–36000 每 100）。", "en": "%d cannot be represented. Use valid steps (50 in 50–26050, 100 in 26100–36000)."],
        "presetLabel": ["zh-Hant": "快速選擇", "zh-Hans": "快速选择", "en": "Quick presets"],
        "colorLabel": ["zh-Hant": "段位顏色", "zh-Hans": "段位颜色", "en": "Stage color"],
        "currentLabel": ["zh-Hant": "目前：%@ DPI · %@", "zh-Hans": "当前：%@ DPI · %@", "en": "Current: %@ DPI · %@"],
        "cancelBtn": ["zh-Hant": "取消", "zh-Hans": "取消", "en": "Cancel"],
        "applyBtn": ["zh-Hant": "套用並驗證", "zh-Hans": "套用并验证", "en": "Apply & Verify"],
        "localErrEncode": ["zh-Hant": "這個 DPI 數值無法精確表示。", "zh-Hans": "这个 DPI 数值无法精确表示。", "en": "This DPI value cannot be represented exactly."],
        "localErrColor": ["zh-Hant": "無法讀取顏色，請重新選擇。", "zh-Hans": "无法读取颜色，请重新选择。", "en": "Could not read color, pick again."],

        // Firmware tab
        "fwCardCurrent": ["zh-Hant": "目前韌體版本", "zh-Hans": "当前固件版本", "en": "Current Firmware"],
        "fwChooseBin": ["zh-Hant": "選擇韌體檔 (.bin)", "zh-Hans": "选择固件文件 (.bin)", "en": "Choose Firmware (.bin)"],
        "fwDropHint": ["zh-Hant": "點上方按鈕選檔，或把官方 .bin 檔拖進這個區域", "zh-Hans": "点上方按钮选文件，或把官方 .bin 文件拖进这个区域", "en": "Click to pick a file, or drag an official .bin file here"],
        "fwCheckOnline": ["zh-Hant": "查詢官方線上韌體", "zh-Hans": "查询官方线上固件", "en": "Check Official Online FW"],
        "fwChecking": ["zh-Hant": "查詢中…", "zh-Hans": "查询中…", "en": "Checking…"],
        "fwOpenOfficialHub": ["zh-Hant": "開官方網頁 HUB 刷機", "zh-Hans": "开官方网页 HUB 刷机", "en": "Open Official Web HUB"],
        "fwCardFile": ["zh-Hant": "韌體檔驗證與硬體比對", "zh-Hans": "固件文件验证与硬件比对", "en": "Firmware Validation"],
        "fwNoFile": ["zh-Hant": "尚未載入韌體檔", "zh-Hans": "尚未加载固件文件", "en": "No firmware file loaded"],
        "fwFileSize": ["zh-Hant": "韌體資料大小", "zh-Hans": "固件数据大小", "en": "Payload size"],
        "fwChipMode": ["zh-Hant": "晶片組合", "zh-Hans": "芯片组合", "en": "Chip layout"],
        "fwSingleChip": ["zh-Hant": "單主控", "zh-Hans": "单主控", "en": "Single-chip"],
        "fwDualChip": ["zh-Hant": "雙晶片（主控＋接收器）", "zh-Hans": "双芯片（主控＋接收器）", "en": "Dual-chip (MCU + receiver)"],
        "fwNormalTarget": ["zh-Hant": "正常模式 VID/PID", "zh-Hans": "正常模式 VID/PID", "en": "Normal VID/PID"],
        "fwBootTarget": ["zh-Hant": "Boot 模式 VID/PID", "zh-Hans": "Boot 模式 VID/PID", "en": "Boot VID/PID"],
        "fwMatchOK": ["zh-Hant": "✓ VID/PID 與目前滑鼠相符，可以刷寫", "zh-Hans": "✓ VID/PID 与目前鼠标相符，可以刷写", "en": "✓ VID/PID matches current mouse"],
        "fwMatchFail": ["zh-Hant": "✗ VID/PID 與目前滑鼠不符，已鎖定禁止刷寫（防止刷錯變磚）", "zh-Hans": "✗ VID/PID 与目前鼠标不符，已锁定禁止刷写（防止刷错变砖）", "en": "✗ VID/PID does not match this mouse — locked to prevent bricking"],
        "fwInvalid": ["zh-Hant": "韌體檔格式或 CRC 校驗失敗：%@", "zh-Hans": "固件文件格式或 CRC 校验失败：%@", "en": "Invalid firmware file / CRC: %@"],
        "fwConfirmLabel": ["zh-Hant": "我已了解刷機風險，並確認滑鼠已接 USB 線", "zh-Hans": "我已了解刷机风险，并确认鼠标已接 USB 线", "en": "I understand the risk and connected the USB data cable"],
        "fwStartBtn": ["zh-Hant": "開始刷寫韌體", "zh-Hans": "开始刷写固件", "en": "Start Firmware Flash"],
        "fwProgressFmt": ["zh-Hant": "刷寫進度 %d%%", "zh-Hans": "刷写进度 %d%%", "en": "Flashing %d%%"],
        "fwDone": ["zh-Hant": "韌體刷寫完成！滑鼠正在重新啟動。", "zh-Hans": "固件刷写完成！鼠标正在重新启动。", "en": "Firmware update complete! Mouse is rebooting."],
        "fwFailed": ["zh-Hant": "刷寫未完成：%@", "zh-Hans": "刷写未完成：%@", "en": "Firmware update stopped: %@"],
        "fwOnlineNone": ["zh-Hant": "官方線上資料庫目前沒有回傳此型號的韌體包，請改用本機 .bin 檔或官方 HUB。", "zh-Hans": "官方线上数据库目前没有回传此型号的固件包，请改用本机 .bin 文件或官方 HUB。", "en": "Official online DB returned no firmware package for this model. Load a .bin file or use Official HUB."],
        "fwOnlineOK": ["zh-Hant": "已從官方下載韌體包並通過驗證", "zh-Hans": "已从官方下载固件包并通过验证", "en": "Downloaded and validated official firmware"],
        "fwSafetyTitle": ["zh-Hant": "刷機前必讀（很長的篇幅我們精簡成這幾句）", "zh-Hans": "刷机前必读（精简版）", "en": "Read before flashing"],
        "fwSafetyBody": ["zh-Hant": "• 官方 V HUB 也要求韌體升級時接 USB 數據線（無線 2.4G 刷機容易斷線變磚）。\n• 只使用官方提供的 .bin；本 App 會先驗證檔案頭 CRC（0x55555555）與內部標示的 Boot/正常 VID/PID。\n• 刷機過程中會暫停本 App 的背景監控，不要拔線、不要關機、不要動滑鼠開關。\n• 雙晶片韌體會先刷接收器再刷主控；過程中 HID 裝置會重新列舉，屬正常現象。", "zh-Hans": "• 官方 V HUB 也要求固件升级时接 USB 数据线（无线 2.4G 刷机容易断线变砖）。\n• 只使用官方提供的 .bin；本 App 会先验证文件头 CRC（0x55555555）与内部标示的 Boot/正常 VID/PID。\n• 刷机过程中会暂停本 App 的背景监控，不要拔线、不要关机、不要动鼠标开关。\n• 双芯片固件会先刷接收器再刷主控；过程中 HID 设备会重新列举，属正常现象。", "en": "• Official V HUB also requires a USB data cable for firmware upgrades (wireless flashing risks bricking).\n• Only use official .bin files. This app verifies header CRC (0x55555555) and embedded Boot/Normal VID/PIDs.\n• Background polling is paused during flashing — do not unplug, power off, or toggle mouse switches.\n• Dual-chip images flash the receiver first, then the MCU; USB re-enumeration is normal."],
        "onState": ["zh-Hant": "開", "zh-Hans": "开", "en": "On"],
        "offState": ["zh-Hant": "關", "zh-Hans": "关", "en": "Off"],
        "editBtn": ["zh-Hant": "編輯", "zh-Hans": "编辑", "en": "Edit"],
        "editTip": ["zh-Hant": "編輯這一組的 DPI 數值與顏色", "zh-Hans": "编辑这一组的 DPI 数值与颜色", "en": "Edit this stage's DPI and color"],
        "footerWaiting": ["zh-Hant": "等待滑鼠醒來", "zh-Hans": "等待鼠标醒来", "en": "Waiting for mouse"],
        "footerNotConnected": ["zh-Hant": "尚未連線", "zh-Hans": "尚未连接", "en": "Not connected yet"],
        "emptyBusyTitle": ["zh-Hant": "正在讀取滑鼠設定…", "zh-Hans": "正在读取鼠标设置…", "en": "Reading mouse settings…"],
        "emptyConnectTitle": ["zh-Hant": "連接你的 VGN 滑鼠", "zh-Hans": "连接你的 VGN 鼠标", "en": "Connect your VGN mouse"],
        "emptySleepBody": ["zh-Hant": "不用再手動按重新連線：動一下滑鼠或按左鍵把它喚醒，App 會在背景自動重連。\n2.4G 接收器要插好。", "zh-Hans": "不用再手动按重新连接：动一下鼠标或按左键把它唤醒，App 会在后台自动重连。\n2.4G 接收器要插好。", "en": "No manual reconnect needed: move the mouse or click to wake it — the app auto-reconnects in the background.\nCheck the 2.4G receiver."],
        "emptyConnectBody": ["zh-Hant": "請確認 2.4G 接收器已插上，或改用有線連接。\n藍牙模式不支援 HID 設定。", "zh-Hans": "请确认 2.4G 接收器已插上，或改用有线连接。\n蓝牙模式不支持 HID 设置。", "en": "Make sure the 2.4G receiver is plugged in, or use a wired connection.\nBluetooth mode does not support HID settings."],
        "readonlyFmt": ["zh-Hant": "唯讀模式：目前只允許對已驗證的 Dragonfly 3 Master 寫入設定。這台讀到的是 %@。", "zh-Hans": "只读模式：目前只允许对已验证的 Dragonfly 3 Master 写入设置。这台读到的是 %@。", "en": "Read-only: writes are only verified for Dragonfly 3 Master. Detected: %@."],
        "retryNow": ["zh-Hant": "立即重試一次（平常不用按）", "zh-Hans": "立即重试一次（平常不用按）", "en": "Retry now (usually not needed)"],
        "testHudHelp": ["zh-Hant": "立即預覽 HP 同款懸浮提示：停留 1.5 秒、淡出 0.4 秒", "zh-Hans": "立即预览 HP 同款悬浮提示：停留 1.5 秒、淡出 0.4 秒", "en": "Preview the HP-style DPI popup: holds 1.5s, fades out over 0.4s"],
        "footerRight": ["zh-Hant": "原生 IOKit HID · 非 VGN 官方軟體", "zh-Hans": "原生 IOKit HID · 非 VGN 官方软件", "en": "Native IOKit HID · Unofficial"],
        "hudPinnedStatus": ["zh-Hant": "懸浮窗常駐中", "zh-Hans": "悬浮窗常驻中", "en": "HUD pinned"],
        "hudShowStatus": ["zh-Hant": "懸浮提示顯示中", "zh-Hans": "悬浮提示显示中", "en": "HUD visible"],

        // Status / operation strings
        "statusApplyingFmt": ["zh-Hant": "正在套用：%@…", "zh-Hans": "正在应用：%@…", "en": "Applying: %@…"],
        "statusAppliedFmt": ["zh-Hant": "已套用並讀回驗證：%@", "zh-Hans": "已套用并读回验证：%@", "en": "Applied & verified: %@"],
        "offlineWakeHint": ["zh-Hant": "滑鼠在睡覺或未連線。先動一下滑鼠（或按左鍵）把它喚醒，再按「重新掃描」。", "zh-Hans": "鼠标在睡觉或未连接。先动一下鼠标（或按左键）把它唤醒，再按「重新扫描」。", "en": "The mouse is asleep or disconnected. Move it (or click) to wake it, then choose Rescan."],
        "opReportRateFmt": ["zh-Hant": "回報率 %d Hz", "zh-Hans": "回报率 %d Hz", "en": "Polling rate %d Hz"],
        "opSleepFmt": ["zh-Hant": "休眠時間 %@", "zh-Hans": "休眠时间 %@", "en": "Sleep timer %@"],
        "opToggleFmt": ["zh-Hant": "%@：%@", "zh-Hans": "%@：%@", "en": "%@: %@"],
        "opActiveDPIFmt": ["zh-Hant": "目前 DPI 段 → 第 %d 段", "zh-Hans": "当前 DPI 档 → 第 %d 档", "en": "Active DPI stage → Stage %d"],
        "opStageCountFmt": ["zh-Hant": "DPI 段數 → %d", "zh-Hans": "DPI 段数 → %d", "en": "DPI stage count → %d"],
        "opDPISheetFmt": ["zh-Hant": "DPI 第 %d 段", "zh-Hans": "DPI 第 %d 档", "en": "DPI Stage %d"]
    ]
}
