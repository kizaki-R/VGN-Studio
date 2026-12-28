using System.Globalization;
using Microsoft.Win32;

namespace Studio;

internal static class Locale
{
    const string Key = @"Software\Kizaki Works\VGNStudio";
    public static readonly string[] Codes = ["zhTW", "zhCN", "en"];
    public static readonly string[] Labels = ["繁體", "简体", "EN"];
    public static readonly string[] Names = ["繁體中文", "简体中文", "English"];

    public static string Code { get; private set; } = Load();

    static string Load()
    {
        try
        {
            using var key = Registry.CurrentUser.OpenSubKey(Key);
            if (key?.GetValue("Language") is string saved && Codes.Contains(saved)) return saved;
        }
        catch (Exception ex) when (ex is UnauthorizedAccessException or IOException or System.Security.SecurityException) { }
        var culture = CultureInfo.CurrentUICulture;
        if (culture.TwoLetterISOLanguageName != "zh") return "en";
        return culture.Name is "zh-CN" or "zh-SG" or "zh-Hans" ? "zhCN" : "zhTW";
    }

    public static bool Set(string code, bool save = true)
    {
        if (!Codes.Contains(code)) return false;
        Code = code;
        if (!save) return true;
        try
        {
            using var key = Registry.CurrentUser.CreateSubKey(Key);
            key.SetValue("Language", code);
            return true;
        }
        catch (Exception ex) when (ex is UnauthorizedAccessException or IOException or System.Security.SecurityException) { return false; }
    }

    public static string Pick(string tw, string cn, string en) => Code switch { "zhCN" => cn, "en" => en, _ => tw };
    public static string Stage(int number, int count) => Pick($"第 {number} / {count} 段", $"第 {number} / {count} 档", $"Stage {number} of {count}");

    // Keep the original protocol error string until display so language changes also
    // update a disconnected mouse without reconnecting or accessing the device.
    public static string Tr(string source)
    {
        if (Code == "zhTW") return source;
        if (source.StartsWith("裝置拒絕指令 ", StringComparison.Ordinal))
            return Tr("裝置拒絕指令") + source["裝置拒絕指令".Length..];
        if (source.StartsWith("第 ", StringComparison.Ordinal) && source.EndsWith(" 段資料異常，已停止寫入", StringComparison.Ordinal))
            return Tr("段位資料異常，已停止寫入");
        return Messages.TryGetValue(source, out var pair) ? Code == "en" ? pair.En : pair.Cn : source;
    }

    static readonly System.Collections.Generic.Dictionary<string, (string Cn, string En)> Messages = new()
    {
        ["裝置總覽"] = ("设备概览", "Overview"),
        ["藍牙已連線"] = ("蓝牙已连接", "Bluetooth connected"),
        ["●   藍牙唯讀模式"] = ("●   蓝牙只读模式", "●   Bluetooth · Read only"),
        ["藍牙唯讀模式"] = ("蓝牙只读模式", "Bluetooth · Read only"),
        ["藍牙電量提示"] = ("蓝牙电量提示", "Bluetooth battery overlay"),
        ["顯示電量"] = ("显示电量", "Show battery"),
        ["Windows 尚未提供這支滑鼠的電量。"] = ("Windows 暂未提供此鼠标的电量。", "Windows has no battery reading for this mouse yet."),
        ["按 Ctrl + Shift + H，可在螢幕上查看電量。"] = ("按 Ctrl + Shift + H 可在屏幕上查看电量。", "Press Ctrl + Shift + H in Studio to see the battery level."),
        ["滑鼠活動檢查"] = ("鼠标活动检查", "Mouse activity check"),
        ["開始檢查"] = ("开始检查", "Start check"),
        ["停止檢查"] = ("停止检查", "Stop check"),
        ["檢查時間 60 秒"] = ("检查时长 60 秒", "60-second check"),
        ["無法開始檢查，請重新連線後再試"] = ("无法开始检查，请重新连接后再试", "Reconnect the mouse and try again."),
        ["開始後移動滑鼠、按鍵或捲動滾輪。只計算這支滑鼠的訊號次數，不儲存座標。離開視窗會停止。"] =
            ("开始后移动鼠标、点击按键或滚动滚轮。只统计此鼠标的信号次数，不保存坐标。离开窗口后停止。", "Start the check, then move, click or scroll. Only reports from this mouse are counted. No coordinates are saved. Leaving this window stops the check."),
        ["藍牙模式只能查看狀態。調整 DPI 或回報率，請改用 2.4 GHz 接收器或 USB 傳輸線。"] =
            ("蓝牙模式只能查看状态。要调整 DPI 或回报率，请改用 2.4 GHz 接收器或 USB 数据线。", "Bluetooth shows status only. Use the 2.4 GHz receiver or a USB data cable to adjust DPI or polling rate."),
        ["接收器可以保持插著，切換連線方式後會自動更新。"] =
            ("接收器可以保持插入，切换连接方式后会自动更新。", "Leave the receiver plugged in. Studio detects connection changes automatically."),
        ["DPI 段位"] = ("DPI 档位", "DPI stages"),
        ["效能調校"] = ("性能调节", "Performance"),
        ["應用程式"] = ("应用设置", "App settings"),
        ["最小化"] = ("最小化", "Minimize"),
        ["最大化或還原"] = ("最大化或还原", "Maximize or restore"),
        ["關閉"] = ("关闭", "Close"),
        ["◌   背景自動重連中"] = ("◌   正在自动重连", "◌   Reconnecting"),
        ["●   即時監測中"] = ("●   实时监测中", "●   Live monitoring"),
        ["已連線"] = ("已连接", "Connected"),
        ["等待連線"] = ("等待连接", "Not connected"),
        ["重新讀取"] = ("重新读取", "Refresh"),
        ["滑鼠設定"] = ("鼠标设置", "Mouse settings"),
        ["讓滑鼠連上 Studio"] = ("连接鼠标", "Connect your mouse"),
        ["喚醒滑鼠"] = ("唤醒鼠标", "Wake the mouse"),
        ["移動滑鼠，確認底部開關在 2.4 GHz 模式。"] = ("移动鼠标，确认底部开关处于 2.4 GHz 模式。", "Move the mouse and check that the switch underneath is set to 2.4 GHz."),
        ["確認連線方式"] = ("检查连接方式", "Check the connection"),
        ["請插入 USB 接收器或接上傳輸線。藍牙模式無法讀取設定。"] = ("请插入 USB 接收器或连接数据线。蓝牙模式无法读取设置。", "Use the USB receiver or a data cable. Bluetooth cannot read settings."),
        ["保持背景連線"] = ("后台自动重连", "Automatic reconnection"),
        ["Studio 會自動重試。若其他程式正在設定滑鼠，請先關閉該程式。"] = ("Studio 会自动重试。请先关闭其他正在配置鼠标的程序。", "Studio retries automatically. Close other mouse configuration apps."),
        ["系統匣快捷面板"] = ("系统托盘快捷面板", "System tray panel"),
        ["關閉主視窗後，仍可從右下角圖示開啟。"] = ("关闭主窗口后，仍可从系统托盘图标打开。", "Reopen Studio from the tray after closing this window."),
        ["偏好設定"] = ("偏好设置", "Preferences"),
        ["上一段"] = ("上一档", "Previous stage"),
        ["下一段"] = ("下一档", "Next stage"),
        ["回報率"] = ("回报率", "Polling rate"),
        ["抬升高度"] = ("抬升高度", "Lift-off distance"),
        ["充電中"] = ("充电中", "Charging"),
        ["剩餘電量"] = ("剩余电量", "Battery"),
        ["快速切換 DPI"] = ("快速切换 DPI", "Quick DPI switch"),
        ["編輯段位"] = ("编辑档位", "Edit stages"),
        ["同步感測器與回報時序"] = ("同步传感器与回报时序", "Sync sensor and USB reports"),
        ["直線修正"] = ("直线修正", "Angle snapping"),
        ["自動修正微小的手部偏移"] = ("自动修正细微的手部偏移", "Smooth small hand movements"),
        ["切換設定前自動備份，寫入後讀回確認。"] = ("修改前自动备份，写入后读回验证。", "Changes are backed up and verified."),
        ["更多效能設定"] = ("更多性能设置", "Performance settings"),
        ["請先切換到要保留的段位"] = ("请先切换到要保留的档位", "First switch to a stage you want to keep."),
        ["啟用段數"] = ("启用档位数", "Enabled stages"),
        ["  使用中"] = ("  使用中", "  Active"),
        ["切換至此段"] = ("切换到此档", "Use this stage"),
        ["編輯"] = ("编辑", "Edit"),
        ["DPI 50–36,000。26,100 起每次增加 100，其餘以 50 為單位。"] = ("DPI 范围为 50–36,000。26,100 起以 100 为步长，其余以 50 为步长。", "50–36,000 DPI. Use steps of 50 below 26,100 and steps of 100 above that."),
        ["X 軸"] = ("X 轴", "X axis"),
        ["Y 軸"] = ("Y 轴", "Y axis"),
        ["色碼"] = ("色值", "Hex color"),
        ["儲存並驗證"] = ("保存并验证", "Save and verify"),
        ["請確認 DPI 級距與六位色碼，例如 #75D6FF。"] = ("请检查 DPI 步长和六位色值，例如 #75D6FF。", "Check the DPI steps and six-digit hex color, such as #75D6FF."),
        ["取消"] = ("取消", "Cancel"),
        ["設定已變更，請重新開啟編輯"] = ("设置已更改，请重新打开编辑窗口", "Settings changed. Open the editor again."),
        ["較高的回報率可縮短回應時間，也會增加耗電量。"] = ("更高的回报率可缩短响应时间，也会增加耗电量。", "Higher polling rates reduce latency and use more power."),
        ["閒置休眠"] = ("空闲休眠", "Sleep after inactivity"),
        ["讓游標沿著更平直的路徑移動"] = ("让光标沿更平直的路径移动", "Keep cursor movements straight"),
        ["波紋抑制"] = ("波纹抑制", "Ripple control"),
        ["減少高 DPI 時的細微抖動"] = ("减少高 DPI 下的细微抖动", "Reduce jitter at high DPI"),
        ["提高感測器取樣頻率，可能增加耗電量"] = ("提高传感器采样频率，可能增加耗电量", "Increase sensor sampling at the cost of battery life"),
        ["視窗與系統匣"] = ("窗口与系统托盘", "Window and system tray"),
        ["關閉視窗時縮到系統匣"] = ("关闭窗口时最小化到系统托盘", "Close to system tray"),
        ["單擊圖示開啟快捷面板，右鍵可結束程式。"] = ("单击图标打开快捷面板，右键可退出程序。", "Click the tray icon for quick settings. Right-click to quit."),
        ["登入 Windows 時啟動"] = ("登录 Windows 时启动", "Start when I sign in"),
        ["自動在系統匣待命，不開啟主視窗。"] = ("自动在系统托盘运行，不打开主窗口。", "Run in the system tray without opening the main window."),
        ["切換 DPI 時顯示提示"] = ("切换 DPI 时显示提示", "Show DPI changes"),
        ["在游標所在螢幕短暫顯示新段位。"] = ("在光标所在的屏幕上短暂显示新档位。", "Briefly show the new stage on the screen with the pointer."),
        ["預覽 DPI 提示"] = ("预览 DPI 提示", "Preview DPI overlay"),
        ["開啟快捷面板"] = ("打开快捷面板", "Open quick settings"),
        ["立即備份"] = ("立即备份", "Back up now"),
        ["滑鼠設定備份"] = ("鼠标设置备份", "Mouse backups"),
        ["每次寫入前，會先在這台電腦儲存完整設定頁。"] = ("每次写入前都会在这台电脑上保存完整的设置页。", "Studio saves a local copy of all settings before each write."),
        ["開啟備份資料夾"] = ("打开备份文件夹", "Open backup folder"),
        ["結束程式"] = ("退出程序", "Quit"),
        ["VGN Studio 快捷設定"] = ("VGN Studio 快捷设置", "VGN Studio quick settings"),
        ["目前 DPI"] = ("当前 DPI", "Current DPI"),
        ["回報率  ·  Hz"] = ("回报率  ·  Hz", "Polling rate  ·  Hz"),
        ["開啟完整設定"] = ("打开完整设置", "Open full settings"),
        ["提示預覽"] = ("提示预览", "Preview"),
        ["開啟 VGN Studio"] = ("打开 VGN Studio", "Open VGN Studio"),
        ["結束 VGN Studio"] = ("退出 VGN Studio", "Quit VGN Studio"),
        ["VGN Studio • 等待滑鼠"] = ("VGN Studio • 等待鼠标", "VGN Studio • Waiting for mouse"),
        ["無法更新登入啟動設定"] = ("无法更新登录启动设置", "Could not update startup settings."),
        ["偏好設定未儲存，請檢查資料夾權限"] = ("偏好设置未保存，请检查文件夹权限", "Cannot save preferences. Check folder permissions."),
        ["正在尋找滑鼠…"] = ("正在查找鼠标…", "Looking for your mouse…"),
        ["正在驗證設定，請稍後再結束"] = ("正在验证设置，请稍后再退出", "Wait for verification before quitting."),
        ["裝置未回應，正在重試"] = ("设备未响应，正在重试", "Device not responding. Retrying…"),
        ["無法讀取裝置，正在重試"] = ("无法读取设备，正在重试", "Cannot read device. Retrying…"),
        ["已儲存 256 位元組設定備份"] = ("已保存 256 字节设置备份", "Saved a 256-byte settings backup."),
        ["備份失敗，請重新讀取"] = ("备份失败，请重新读取", "Backup failed. Refresh and try again."),
        ["無法確認設定檔，已停止操作"] = ("无法确认配置文件，已停止操作", "Could not verify the active profile. Operation stopped."),
        ["無法存取本機備份資料夾"] = ("无法访问本地备份文件夹", "Cannot open the local backup folder."),
        ["連線已中斷"] = ("连接已断开", "Connection lost"),
        ["備份並驗證中…"] = ("正在备份并验证…", "Backing up and verifying…"),
        ["設定已讀回確認"] = ("设置已读回验证", "Settings verified"),
        ["設定未確認，請重新讀取"] = ("设置未确认，请重新读取", "Settings unverified. Refresh to check."),
        ["USB 有線"] = ("USB 有线", "USB wired"),
        ["2.4 GHz 無線"] = ("2.4 GHz 无线", "2.4 GHz wireless"),
        ["滑鼠設定不完整，請重新連線"] = ("鼠标设置不完整，请重新连接", "Incomplete settings. Reconnect your mouse."),
        ["效能設定檢查失敗"] = ("性能设置检查失败", "Performance settings failed validation."),
        ["HID 回覆檢查失敗"] = ("HID 响应检查失败", "Invalid HID response."),
        ["EEPROM 回覆位置或長度不符"] = ("EEPROM 响应位置或长度不符", "Invalid EEPROM address or length."),
        ["僅支援 Dragonfly 3 Master，已停止操作"] = ("仅支持 Dragonfly 3 Master，已停止操作", "Only Dragonfly 3 Master is supported."),
        ["滑鼠休眠中，移動滑鼠即可喚醒"] = ("鼠标休眠中，移动鼠标即可唤醒", "Move your mouse to wake it up."),
        ["設定已變更，請重新讀取後再試"] = ("设置已更改，请重新读取后再试", "Settings changed. Refresh and try again."),
        ["設定超出此裝置支援的範圍"] = ("设置超出此设备支持的范围", "This setting is out of range."),
        ["寫入後讀回不符，請檢查備份"] = ("写入后读回不符，请检查备份", "Verification failed. Check your backup."),
        ["無法列舉 HID 裝置"] = ("无法枚举 HID 设备", "Cannot list HID devices."),
        ["裝置清單已變更，正在重試"] = ("设备列表已变更，正在重试", "Device list changed. Retrying…"),
        ["裝置忙碌，請先關閉其他滑鼠設定程式"] = ("设备忙碌，请先关闭其他鼠标设置程序", "Device busy. Close other mouse apps."),
        ["等待 USB 接收器或有線滑鼠"] = ("等待 USB 接收器或有线鼠标", "Connect the USB receiver or wired mouse."),
        ["已中斷連線"] = ("连接已断开", "Disconnected"),
        ["語言"] = ("语言", "Language"),
        ["裝置拒絕指令"] = ("设备拒绝指令", "Device rejected command"),
        ["段位資料異常，已停止寫入"] = ("档位数据异常，已停止写入", "Invalid DPI data. Write stopped."),
        ["DPI 範圍為 50–36,000。26,100 起每次增加 100，其餘每次增加 50。"] = ("DPI 范围为 50–36,000，26,100 起步长为 100，其余为 50。", "Use 50–36,000 DPI in steps of 50, or 100 from 26,100."),
#if DEBUG
        ["模擬模式"] = ("模拟模式", "Demo"),
        ["正在連線，請稍後再試"] = ("正在连接，请稍后再试", "Connecting. Try again shortly."),
        ["預覽已更新，未寫入滑鼠"] = ("预览已更新，未写入鼠标", "Preview updated. Nothing was written."),
#endif
    };
}
