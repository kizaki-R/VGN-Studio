using System.Windows.Controls.Primitives;
using System.Windows.Input;
using Path = System.IO.Path;
using System.Windows.Shell;
using System.Windows.Media.Imaging;
using System.Windows.Automation;

namespace Studio;

public sealed partial class Shell : Window
{
    readonly App app;
    readonly StackPanel nav = Stack();
    readonly ScrollViewer scroll = new() { VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
    readonly TextBlock title = T("", 23, Text, true);
    readonly StackPanel actions = Row();
    readonly TextBlock status = T("", 12, Glow, true);
    public readonly TextBlock Message = T("", 12, Glow);
    public readonly StackPanel Body = Stack();
    string[] names => [Tr("裝置總覽"), Tr("DPI 段位"), Tr("效能調校"), Tr("應用程式")];
    readonly string[] symbols = ["\uE80F", "\uE7C9", "\uE9D9", "\uE713"];
    static readonly string Version = typeof(Shell).Assembly.GetName().Version!.ToString(3);
    readonly StackPanel buttons;
    int tab;
    public Shell(App owner)
    {
        app = owner; Title = "VGN Studio"; Width = 988; Height = 720; MinWidth = 830; MinHeight = 520;
        MaxHeight = Math.Max(570, SystemParameters.WorkArea.Height);
        WindowStartupLocation = WindowStartupLocation.CenterScreen;
        Icon = BitmapFrame.Create(new Uri("pack://application:,,,/Logo.png"));
        Background = Ink("#0D111C");
        WindowChrome.SetWindowChrome(this, new WindowChrome
        {
            CaptionHeight = 43,
            CornerRadius = new CornerRadius(0),
            GlassFrameThickness = new Thickness(0),
            ResizeBorderThickness = new Thickness(6),
            UseAeroCaptionButtons = false
        });
        buttons = Row(Glyph("\uE921", Tr("最小化"), () => WindowState = WindowState.Minimized),
           Glyph("\uE922", Tr("最大化或還原"), () => WindowState = WindowState == WindowState.Maximized ? WindowState.Normal : WindowState.Maximized),
           Glyph("\uE8BB", Tr("關閉"), Close)).Space(right: 5);
        WindowChrome.SetIsHitTestVisibleInChrome(buttons, true);
        var mark = new Image { Source = Icon, Width = 32, Height = 32, Clip = new RectangleGeometry(new Rect(1.5, 1.5, 29, 29), 7, 7) };
        var brand = Row(mark, T("VGN Studio", 18, Text, true).Space(10));
        var rail = new DockPanel();
        DockPanel.SetDock(brand, Dock.Top); rail.Children.Add(brand.Space(20, 22, 0, 32));
        var footer = Stack(GlyphRow(3), T($"Windows   /   v{Version}", 12, "#8796B6").Space(14, 14, 0, 4)).Space(12, 0, 12, 18);
        DockPanel.SetDock(footer, Dock.Bottom); rail.Children.Add(footer);
        rail.Children.Add(nav.Space(12, 0, 12));
        var side = new Border { Width = 196, Background = Ink("#121826"), BorderBrush = Ink("#212A3B"), BorderThickness = new Thickness(0, 0, 1, 0), Child = rail };
        var root = new DockPanel { Background = Ink("#0D111C") }; DockPanel.SetDock(side, Dock.Left); root.Children.Add(side);
        var page = new DockPanel();
        DockPanel.SetDock(buttons, Dock.Top); buttons.HorizontalAlignment = HorizontalAlignment.Right; buttons.Height = 40;
        page.Children.Add(buttons);
        var header = Pair(title, actions).Space(28, 0, 28, 19); DockPanel.SetDock(header, Dock.Top); page.Children.Add(header);
        var bottom = Pair(status, Message).Space(28, 10, 28, 16); DockPanel.SetDock(bottom, Dock.Bottom); page.Children.Add(bottom);
        scroll.Content = Body.Space(28, 0, 28, 5); page.Children.Add(scroll); root.Children.Add(page); Content = root;
        StateChanged += (_, _) => root.Margin = WindowState == WindowState.Maximized ? new Thickness(8) : new Thickness(0);
        Deactivated += (_, _) => StopActivity();
        IsVisibleChanged += (_, _) => { if (!IsVisible) StopActivity(); };
        Closed += (_, _) => StopActivity();
        Closing += (_, e) =>
        {
            if (app.Exiting) return;
            e.Cancel = true;
            if (app.Prefs.ToTray) Hide(); else Dispatcher.BeginInvoke(app.Quit);
        };
        PreviewKeyDown += (_, e) =>
        {
            if (app.Bluetooth != null && e.Key == Key.H && Keyboard.Modifiers == (ModifierKeys.Control | ModifierKeys.Shift))
            { app.Preview(); e.Handled = true; }
            if (e.Key == Key.F5) { _ = app.Rescan(); e.Handled = true; }
            if (Keyboard.Modifiers == ModifierKeys.Control && e.Key >= Key.D1 && e.Key <= Key.D4) { Navigate(e.Key - Key.D1); e.Handled = true; }
        };
        Render();
    }
    Button GlyphRow(int i)
    {
        var b = Btn(names[i], () => Navigate(i)).Space(bottom: 6);
        b.HorizontalContentAlignment = HorizontalAlignment.Left;
        b.Padding = new Thickness(14, 12, 6, 12);
        b.Content = Row(Ui.Icon(symbols[i], 17, tab == i ? Accent : Muted).Space(right: 13), T(names[i], 14, tab == i ? Text : Muted, true));
        b.BorderBrush = Brushes.Transparent;
        b.Background = tab == i ? Gradient("#27385E", "#222B48") : Brushes.Transparent;
        b.ToolTip = $"{names[i]}    Ctrl+{i + 1}";
        if (app.Bluetooth != null && i is 1 or 2)
        {
            b.IsEnabled = false;
            b.ToolTip = Tr("藍牙模式只能查看狀態。調整 DPI 或回報率，請改用 2.4 GHz 接收器或 USB 傳輸線。");
            ToolTipService.SetShowOnDisabled(b, true);
        }
        return b;
    }
    public void Navigate(int page)
    {
        if (app.Bluetooth != null && page is 1 or 2) return;
        if (page != 0) StopActivity();
        tab = page; scroll.ScrollToTop(); Render(); Reveal(Body);
    }
    public void Render()
    {
        var ble = app.Bluetooth;
        if (ble != null && tab is 1 or 2) { tab = 0; scroll.ScrollToTop(); }
        if (activityPath != ble?.MousePath) { StopActivity(); activityResult = false; activityPath = ble?.MousePath; }
        title.Text = names[tab];
        bool connected = app.Data != null || ble != null;
        status.Text = ble != null ? Tr("●   藍牙唯讀模式") : connected ? Tr("●   即時監測中") : Tr("◌   背景自動重連中");
        status.Foreground = Ink(connected ? Glow : Muted);
        string[] tips = [Tr("最小化"), Tr("最大化或還原"), Tr("關閉")];
        for (int i = 0; i < tips.Length; i++)
        {
            var button = (Button)buttons.Children[i];
            button.ToolTip = tips[i];
            AutomationProperties.SetName(button, tips[i]);
        }
        actions.Children.Clear();
        actions.Children.Add(LanguageBar(app).Space(right: 10));
        actions.Children.Add(T(connected ? app.Status : Tr("等待連線"), 13, connected ? Glow : Muted, true).Space(right: 10));
        if (connected || tab == 3)
            actions.Children.Add(Btn(Tr("重新讀取"), async () => await app.Rescan(), false, "\uE72C"));
        nav.Children.Clear();
        nav.Children.Add(T(Tr("滑鼠設定"), 12, "#8696B6", true).Space(15, 0, 0, 12));
        for (int i = 0; i < 3; i++) nav.Children.Add(GlyphRow(i));
        if (nav.Parent is DockPanel rail && rail.Children[1] is StackPanel footer)
        {
            footer.Children.RemoveAt(0); footer.Children.Insert(0, GlyphRow(3));
        }
        Body.Children.Clear();
        if (tab == 3) Preferences();
        else if (ble != null) BluetoothPanel(ble);
        else if (app.Data == null) Offline();
        else if (tab == 0) Dashboard(app.Data);
        else if (tab == 1) DpiTab(app.Data);
        else Performance(app.Data);
    }
    Border Hero(StackPanel content)
    {
        var g = new Grid();
        g.Children.Add(new MouseArt { HorizontalAlignment = HorizontalAlignment.Right, Width = 261, Height = 182, Margin = new Thickness(0, -2, 0, -2) });
        g.Children.Add(content.Space(24, 18, 0, 18));
        var box = Box(g, 0, 18, line: "#384D80"); box.Background = Gradient("#1C3158", "#212348");
        return box;
    }
    void Add(FrameworkElement el, double gap = 14) => Body.Children.Add(el.Space(bottom: gap));
    static TextBlock Sub(string text) => T(text, 16, Text, true).Space(bottom: 13);
    static StackPanel Sub(string text, Setting setting) =>
        WithHelp(T(text, 16, Text, true), setting).Space(bottom: 11);
    void Offline()
    {
        var refresh = Btn(Tr("重新讀取"), async () => await app.Rescan(), true, "\uE72C");
        refresh.HorizontalAlignment = HorizontalAlignment.Left;
        var hint = T(app.Status, 14, "#CAD8F9"); hint.TextWrapping = TextWrapping.Wrap; hint.Width = 310; hint.HorizontalAlignment = HorizontalAlignment.Left;
        Add(Hero(Stack(T("VGN   /   DRAGONFLY", 12, "#93CCFF", true),
            T("Dragonfly 3 Master", 26, Text, true).Space(top: 5), hint.Space(top: 6, bottom: 18), refresh)));
        Add(Box(Stack(Sub(Tr("讓滑鼠連上 Studio")),
            Help("\uE962", Tr("喚醒滑鼠"), Tr("移動滑鼠，確認底部開關在 2.4 GHz 模式。")),
            Help("\uE968", Tr("確認連線方式"), Tr("請插入 USB 接收器或接上傳輸線。藍牙模式無法讀取設定。")),
            Help("\uE72C", Tr("保持背景連線"), Tr("Studio 會自動重試。若其他程式正在設定滑鼠，請先關閉該程式。")))));
        Add(Box(Pair(Stack(T(Tr("系統匣快捷面板"), 14, Text, true), T(Tr("關閉主視窗後，仍可從右下角圖示開啟。"), 13, Muted).Space(top: 4)),
            Btn(Tr("偏好設定"), () => Navigate(3), false, "\uE713")), 16));
    }
    static Grid Help(string icon, string heading, string text)
    {
        var detail = T(text, 13, Muted).Space(top: 4);
        detail.TextWrapping = TextWrapping.Wrap;
        var grid = new Grid();
        grid.ColumnDefinitions.Add(new() { Width = GridLength.Auto });
        grid.ColumnDefinitions.Add(new());
        grid.Children.Add(
        Box(Ui.Icon(icon, 17, Accent), 10, 10, "#202C47", "#253455").Space(right: 14));
        var body = Stack(T(heading, 14, Text, true), detail);
        Grid.SetColumn(body, 1);
        grid.Children.Add(body);
        return grid.Space(top: 7, bottom: 9);
    }
    void Dashboard(State s)
    {
        Add(Hero(Stack(Row(T("Dragonfly 3 Master", 22, Text, true), T(Tr(s.Connection), 12, "#99DBFF", true).Space(14)),
            Row(T(s.Dpi.ToString("N0"), 51, Text, true), T("DPI", 17, "#A9C3F8", true).Space(10, 20)),
            Row(T(Stage(s.Current + 1, s.Count), 13, "#BBD0FA"), Glyph("\uE76B", Tr("上一段"), async () => await app.Set(4, (s.Current + s.Count - 1) % s.Count)).Space(10),
                Glyph("\uE76C", Tr("下一段"), async () => await app.Set(4, (s.Current + 1) % s.Count))))));
        UniformGrid metrics = new() { Rows = 1 };
        void Metric(string glyph, string label, string value, int n, Setting setting)
        {
            metrics.Children.Add(Box(Stack(Row(Ui.Icon(glyph, 15, Accent).Space(right: 9), WithHelp(T(label, 13, Muted), setting)), T(value, 21, Text, true).Space(top: 4)), 15).Space(n == 0 ? 0 : 5, 0, n == 2 ? 0 : 5));
        }
        Metric("\uE9D9", Tr("回報率"), $"{s.Hertz:N0} Hz", 0, Setting.Rate);
        Metric("\uE74A", Tr("抬升高度"), $"{s.Page[10]} mm", 1, Setting.Lift);
        Metric("\uE83F", s.Charging ? Tr("充電中") : Tr("剩餘電量"), s.Battery is int pct ? $"{pct}%" : "—", 2, Setting.Battery);
        Add(metrics);
        Add(Box(Stack(Pair(WithHelp(T(Tr("快速切換 DPI"), 16, Text, true), Setting.Dpi), Btn(Tr("編輯段位"), () => Navigate(1), false, "\uE70F")).Space(bottom: 9), Stages(app))));
        var toggles = new UniformGrid { Rows = 1 };
        toggles.Children.Add(Switch(s, 171, Setting.Sync, "Motion Sync", Tr("同步感測器與回報時序")).Space(right: 18));
        toggles.Children.Add(Switch(s, 175, Setting.Straight, Tr("直線修正"), Tr("自動修正微小的手部偏移")).Space(18));
        Add(Box(toggles));
        Add(Pair(T(Tr("切換設定前自動備份，寫入後讀回確認。"), 12, Muted),
            Btn(Tr("更多效能設定"), () => Navigate(2), false, "\uE713")), 0);
    }
    Grid Switch(State s, int addr, Setting setting, string text, string detail) => Toggle(setting, text, detail, s.Page[addr] == 1, async v => await app.Set(addr, v ? 1 : 0));
    void DpiTab(State s)
    {
        var active = T(Pick($"目前使用第 {s.Current + 1} 段", $"当前使用第 {s.Current + 1} 档", $"Stage {s.Current + 1} active"), 13, Glow, true);
        var count = Choices(Enumerable.Range(1, 8).ToArray(), s.Count, async v =>
        {
            if (v <= s.Current) { app.Notice(Tr("請先切換到要保留的段位")); return; }
            await app.Set(2, v);
        });
        Add(Box(Stack(Pair(Sub(Tr("啟用段數"), Setting.StageCount), active), count)));
        var cards = new UniformGrid { Columns = 2 };
        for (int i = 0; i < s.Count; i++)
        {
            int index = i; bool used = i == s.Current;
            string dpi = $"{Codec.Axis(s.Page, i):N0}";
            if (Codec.Axis(s.Page, i, 1) != Codec.Axis(s.Page, i)) dpi += $" × {Codec.Axis(s.Page, i, 1):N0}";
            var marker = new System.Windows.Shapes.Ellipse { Fill = Ink(s.Color(i)), Width = 11, Height = 11 };
            var left = Row(T($"0{i + 1}", 14, Muted, true).Space(right: 10), marker.Space(right: 10),
                Stack(WithHelp(T($"{dpi} DPI", dpi.Length > 10 ? 14 : 16, Text, true), Setting.Dpi), T(s.Color(i), 12, Muted).Space(top: 3)));
            var right = Pair(used ? Row(Ui.Icon("\uE73E", 14, Glow), T(Tr("  使用中"), 13, Glow, true)) : Btn(Tr("切換至此段"), async () => await app.Set(4, index)),
                Btn(Tr("編輯"), () => Edit(s, index), false, "\uE70F").Space(12));
            cards.Children.Add(Box(Stack(left, right.Space(top: 8)), 12, 13, used ? "#1B2946" : PanelBg, used ? "#597BDB" : Line).Space(i % 2 * 5, 0, (1 - i % 2) * 5, 9));
        }
        Add(cards, 0);
    }
    void Edit(State s, int i)
    {
        Window dlg = new()
        {
            Title = Pick($"編輯第 {i + 1} 段", $"编辑第 {i + 1} 档", $"Edit stage {i + 1}"),
            Owner = this,
            Width = 446,
            SizeToContent = SizeToContent.Height,
            ResizeMode = ResizeMode.NoResize,
            ShowInTaskbar = false,
            WindowStartupLocation = WindowStartupLocation.CenterOwner,
            Background = Ink(PanelBg)
        };
        var x = new TextBox { Text = Codec.Axis(s.Page, i).ToString(), MaxLength = 5 };
        var y = new TextBox { Text = Codec.Axis(s.Page, i, 1).ToString(), MaxLength = 5 };
        var color = new TextBox { Text = s.Color(i), MaxLength = 7 };
        var note = T(Tr("DPI 50–36,000。26,100 起每次增加 100，其餘以 50 為單位。"), 13, Muted); note.TextWrapping = TextWrapping.Wrap;
        var fields = new UniformGrid { Rows = 1 };
        foreach (var (name, box, setting) in new[] { (Tr("X 軸"), x, Setting.X), (Tr("Y 軸"), y, Setting.Y), (Tr("色碼"), color, Setting.Color) })
        {
            AutomationProperties.SetName(box, name);
            fields.Children.Add(Stack(WithHelp(T(name, 13, Muted), setting).Space(bottom: 4), box).Space(right: 7));
        }
        byte[]? record = null, rgb = null;
        var palette = new UniformGrid { Rows = 1 };
        foreach (string code in new[] { "#FF535E", "#FFAA53", "#FFDE58", "#63E6AC", "#45DEF5", "#6475FF", "#B489FF", "#FF70BE" })
        {
            var swatch = Btn(code, () => color.Text = code).Space(right: 6);
            swatch.Content = new System.Windows.Shapes.Ellipse { Width = 16, Height = 16, Fill = Ink(code) };
            swatch.ToolTip = code;
            swatch.Padding = new Thickness(4, 7, 4, 7);
            palette.Children.Add(swatch);
        }
        color.TextChanged += (_, _) =>
        {
            string hex = color.Text.TrimStart('#');
            color.BorderBrush = hex.Length == 6 && hex.All(Uri.IsHexDigit) ? Ink("#" + hex) : Ink("#FF8B83");
        };
        var apply = Btn(Tr("儲存並驗證"), () =>
        {
            try
            {
                var dpi = Codec.Dpi(int.Parse(x.Text), int.Parse(y.Text));
                byte[] c = Convert.FromHexString(color.Text.TrimStart('#'));
                if (c.Length != 3) throw new FormatException();
                record = dpi; rgb = Codec.Record(c); dlg.DialogResult = true;
            }
            catch { note.Foreground = Ink("#FFA18F"); note.Text = Tr("請確認 DPI 級距與六位色碼，例如 #75D6FF。"); }
        }, true);
        apply.IsDefault = true;
        var cancel = Btn(Tr("取消"), dlg.Close); cancel.IsCancel = true;
        dlg.Content = Stack(Sub(Pick($"第 {i + 1} 段設定", $"第 {i + 1} 档设置", $"Stage {i + 1} settings")), fields, Choices([400, 800, 1600, 3200, 6400], 0, n => x.Text = y.Text = n.ToString()).Space(top: 15),
            palette.Space(top: 12), note.Space(top: 14, bottom: 18), Pair(cancel, apply)).Space(22, 22, 22, 22);
        if (dlg.ShowDialog() == true && record != null && rgb != null) _ = SaveStage();
        async Task SaveStage()
        {
            int addr = 12 + 4 * i;
            if (app.Data == null || app.Data.Profile != s.Profile || !app.Data.Page.SequenceEqual(s.Page)) { app.Notice(Tr("設定已變更，請重新開啟編輯")); return; }
            if (!record!.SequenceEqual(s.Page[addr..(addr + 4)])) await app.Change(addr, record);
            if (app.Data != null && record.SequenceEqual(app.Data.Page[addr..(addr + 4)]) && !rgb!.SequenceEqual(app.Data.Page[(addr + 32)..(addr + 36)]))
                await app.Change(addr + 32, rgb);
        }
    }
    void Performance(State s)
    {
        Add(Box(Stack(Pair(Sub(Tr("回報率"), Setting.Rate), T(Pick("最高 ", "最高 ", "Up to ") + $"{s.MaxHz:N0} Hz", 13, Muted)),
            Choices(Codec.Rates.Where(h => h <= s.MaxHz).ToArray(), s.Hertz, async v => await app.Set(0, Codec.RawHz(v)), Hz),
            T(Tr("較高的回報率可縮短回應時間，也會增加耗電量。"), 12, Muted).Space(top: 8)), 14), 10);
        Add(Box(Stack(Sub(Tr("抬升高度"), Setting.Lift), Choices([1, 2], s.Page[10], async v => await app.Set(10, v), n => $"{n} mm"),
            Sub(Tr("閒置休眠"), Setting.Sleep).Space(0, 14, 0, 10), Choices(Codec.Sleep, s.Page[173], async v => await app.Set(173, v), n => n < 6 ? $"{n * 10}" + Pick(" 秒", " 秒", " s") : $"{n / 6}" + Pick(" 分", " 分", " min"))), 14), 10);
        Add(Box(Stack(Switch(s, 171, Setting.Sync, "Motion Sync", Tr("同步感測器與回報時序")),
            Switch(s, 175, Setting.Straight, Tr("直線修正"), Tr("讓游標沿著更平直的路徑移動")).Space(top: 10),
            Switch(s, 177, Setting.Ripple, Tr("波紋抑制"), Tr("減少高 DPI 時的細微抖動")).Space(top: 10),
            Switch(s, 225, Setting.Fps, "FPS 20K", Tr("提高感測器取樣頻率，可能增加耗電量")).Space(top: 10)), 14), 0);
    }
    void Preferences()
    {
        Add(Box(Stack(Sub(Tr("視窗與系統匣")),
            Toggle(Setting.Tray, Tr("關閉視窗時縮到系統匣"), Tr("單擊圖示開啟快捷面板，右鍵可結束程式。"), app.Prefs.ToTray, v => { app.Prefs.ToTray = v; app.Save(); }),
            Toggle(Setting.Login, Tr("登入 Windows 時啟動"), Tr("自動在系統匣待命，不開啟主視窗。"), app.StartOnLogin, v => { app.StartOnLogin = v; Render(); }).Space(top: 22),
            Toggle(Setting.Overlay, Tr("切換 DPI 時顯示提示"), Tr("在游標所在螢幕短暫顯示新段位。"), app.Prefs.Hud, v => { app.Prefs.Hud = v; app.Save(); }).Space(top: 22),
            Row(Btn(Tr(app.Bluetooth == null ? "預覽 DPI 提示" : "顯示電量"), app.Preview, false, "\uE7F4"), Btn(Tr("開啟快捷面板"), () => app.Quick.Toggle(), false, "\uE8A7").Space(10)).Space(top: 20))));
        var backup = Btn(Tr("立即備份"), () => app.OpenBackups(true), true);
        backup.IsEnabled = app.Data != null;
        Add(Box(Stack(Sub(Tr("滑鼠設定備份"), Setting.Backup), T(Tr("每次寫入前，會先在這台電腦儲存完整設定頁。"), 13, Muted),
            Row(backup, Btn(Tr("開啟備份資料夾"), () => app.OpenBackups(false), false, "\uE838").Space(10)).Space(top: 16))));
        Add(Box(Pair(Stack(T("VGN Studio   ·   Windows", 16, Text, true), T($"{Version}   /   Dragonfly 3 Master   /   " + Pick("非官方工具", "非官方工具", "Unofficial"), 13, Muted).Space(top: 6)),
            Btn(Tr("結束程式"), app.Quit, false, "\uE7E8"))));
    }
}
