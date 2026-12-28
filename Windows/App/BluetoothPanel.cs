namespace Studio;

public sealed partial class Shell
{
    readonly MouseActivity activity = new();
    readonly DispatcherTimer activityTimer = new() { Interval = TimeSpan.FromMilliseconds(250) };
    string? activityPath;
    bool activityResult;
    TextBlock? counts;
    Button? activityButton;

    void StopActivity()
    {
        if (!activity.Running) return;
        activityTimer.Stop();
        activityTimer.Tick -= ActivityTick;
        activity.Dispose();
        RefreshActivity();
    }

    void ActivityTick(object? sender, EventArgs e)
    {
        if (activity.Seconds == 0) StopActivity();
        else RefreshActivity();
    }

    void ToggleActivity()
    {
        if (activity.Running) { StopActivity(); return; }
        if (app.Bluetooth == null || !activity.Start(this, app.Bluetooth.MousePath))
        {
            app.Notice(Tr("無法開始檢查，請重新連線後再試"));
            return;
        }
        activityResult = true;
        activityTimer.Tick += ActivityTick;
        activityTimer.Start();
        RefreshActivity();
    }

    void RefreshActivity()
    {
        if (counts == null || activityButton == null) return;
        string label = activity.Running ? $"{Tr("停止檢查")}  {activity.Seconds}s" : Tr("開始檢查");
        activityButton.Content = label;
        System.Windows.Automation.AutomationProperties.SetName(activityButton, label);
        counts.Text = activityResult
            ? Pick($"移動 {activity.Moves:N0}　按鍵與滾輪 {activity.Actions:N0}",
                $"移动 {activity.Moves:N0}　按键和滚轮 {activity.Actions:N0}",
                $"Motion {activity.Moves:N0}   Buttons / wheel {activity.Actions:N0}")
            : Tr("檢查時間 60 秒");
    }

    void BluetoothPanel(BluetoothMouse ble)
    {
        static TextBlock Note(string text)
        {
            var t = T(text, 13, Muted);
            t.TextWrapping = TextWrapping.Wrap;
            t.LineHeight = 20;
            return t;
        }
        var meter = new Grid { Width = 248, Height = 6, HorizontalAlignment = HorizontalAlignment.Left };
        meter.Children.Add(new Border { Background = Ink("#3C4D74"), CornerRadius = new CornerRadius(3) });
        if (ble.Battery is int level)
            meter.Children.Add(new Border { Background = Gradient("#68AFFB", "#57E4D0"), Width = 2.48 * level,
                HorizontalAlignment = HorizontalAlignment.Left, CornerRadius = new CornerRadius(3) });
        Add(Hero(Stack(Row(Ui.Icon("\uE702", 16, "#93CCFF"), T("Bluetooth LE", 13, "#9AD9FF", true).Space(6)),
            T("Dragonfly 3 Master", 24, Text, true).Space(top: 5),
            Row(T(ble.Level, 38, Glow, true), WithHelp(T(Tr("剩餘電量"), 13, "#D0DDF8"), Setting.Battery).Space(12, 7)),
            meter.Space(top: 7))));

        var batteryInfo = ble.Battery == null ? Tr("Windows 尚未提供這支滑鼠的電量。") :
            Tr("按 Ctrl + Shift + H，可在螢幕上查看電量。");
        Add(Box(Pair(Stack(T(Tr("藍牙電量提示"), 15, Text, true), Note(batteryInfo).Space(top: 4, right: 12)),
            Btn(Tr("顯示電量"), app.Preview, true, "\uE7F4"))));

        activityButton = Btn(Tr("開始檢查"), ToggleActivity);
        counts = T("", 13, Glow, true);
        counts.TextWrapping = TextWrapping.Wrap;
        RefreshActivity();
        Add(Box(Stack(T(Tr("滑鼠活動檢查"), 15, Text, true),
            Note(Tr("開始後移動滑鼠、按鍵或捲動滾輪。只計算這支滑鼠的訊號次數，不儲存座標。離開視窗會停止。")).Space(top: 6),
            Pair(counts.Space(right: 8), activityButton).Space(top: 12))));

        Add(Box(Stack(Row(Ui.Icon("\uE72E", 14, Accent), T(Tr("藍牙唯讀模式"), 15, Text, true).Space(8)),
            Note(Tr("藍牙模式只能查看狀態。調整 DPI 或回報率，請改用 2.4 GHz 接收器或 USB 傳輸線。")).Space(top: 6),
            Note(Tr("接收器可以保持插著，切換連線方式後會自動更新。")).Space(top: 2))), 0);
    }
}
