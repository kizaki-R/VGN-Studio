using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media.Animation;
using System.Runtime.InteropServices;
using Forms = System.Windows.Forms;
using System.Windows.Controls.Primitives;

namespace Studio;

public class Floating : Window
{
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr hwnd, IntPtr after, int x, int y, int w, int h, uint flags);
    [DllImport("user32.dll")] static extern uint GetDpiForWindow(IntPtr hwnd);
    protected Floating()
    {
        WindowStyle = WindowStyle.None; ResizeMode = ResizeMode.NoResize; AllowsTransparency = true;
        Background = Brushes.Transparent; Topmost = true; ShowInTaskbar = false;
        SizeToContent = SizeToContent.Height;
    }
    protected void Position(bool overlay)
    {
        var cursor = Forms.Cursor.Position;
        var screen = Forms.Screen.FromPoint(cursor);
        var area = screen.WorkingArea;
        var handle = new WindowInteropHelper(this).EnsureHandle();
        const uint flags = 0x15;
        SetWindowPos(handle, IntPtr.Zero, area.Left + 5, area.Top + 5, 0, 0, flags);
        UpdateLayout();
        double scale = GetDpiForWindow(handle) / 96.0;
        int w = (int)Math.Ceiling(ActualWidth * scale), h = (int)Math.Ceiling(ActualHeight * scale);
        int x = overlay ? area.Left + (area.Width - w) / 2 : cursor.X - w / 2;
        int y = overlay ? area.Top + 32 : cursor.Y - h - 12;
        if (!overlay && y < area.Top) y = cursor.Y + 12;
        SetWindowPos(handle, IntPtr.Zero,
            Math.Clamp(x, area.Left + 8, Math.Max(area.Left + 8, area.Right - w - 8)),
            Math.Clamp(y, area.Top + 8, Math.Max(area.Top + 8, area.Bottom - h - 8)), 0, 0, flags);
    }
}

public sealed class Quick : Floating
{
    readonly App app;
    public StackPanel Body = Stack();
    DateTime hidden;
    public Quick(App owner)
    {
        app = owner; Width = 366;
        Content = Box(Body, 18, 18, "#121928", "#384967");
        Deactivated += (_, _) => { Hide(); hidden = DateTime.UtcNow; };
        Closing += (_, e) => { if (!app.Exiting) { e.Cancel = true; Hide(); } };
        PreviewKeyDown += (_, e) =>
        {
            HelpButton.Escape(this, e);
            if (!e.Handled && e.Key == Key.Escape) Hide();
        };
        Render();
    }
    public void Toggle()
    {
        if (IsVisible) { Hide(); return; }
        if ((DateTime.UtcNow - hidden).TotalMilliseconds < 250) return;
        Render(); Opacity = 0; Show(); Position(false); Opacity = 1; Activate(); Reveal(Body);
    }
    public void Render()
    {
        Title = Tr("VGN Studio 快捷設定");
        Body.Children.Clear();
        var s = app.Data;
        var msg = T(app.Status, 12, s == null ? Muted : Glow, true);
        msg.TextTrimming = TextTrimming.CharacterEllipsis;
        if (app.Bluetooth != null) msg.Foreground = Ink(Glow);
        msg.MaxWidth = 258; msg.HorizontalAlignment = HorizontalAlignment.Left;
        Body.Children.Add(Pair(Stack(T("Dragonfly 3 Master", 17, Text, true), msg.Space(top: 4)),
            Glyph("\uE72C", Tr("重新讀取"), async () => await app.Rescan())).Space(bottom: 15));
        Body.Children.Add(LanguageBar(app).Space(bottom: 12));
        if (app.Bluetooth is { } ble)
        {
            var info = T(Tr("藍牙模式只能查看狀態。調整 DPI 或回報率，請改用 2.4 GHz 接收器或 USB 傳輸線。"), 13, Muted);
            info.TextWrapping = TextWrapping.Wrap;
            Body.Children.Add(Box(Stack(WithHelp(T(Tr("剩餘電量"), 13, Muted), Setting.Battery),
                Pair(T(ble.Level, 30, Glow, true), Btn(Tr("顯示電量"), app.Preview)),
                info.Space(top: 8)), 14, 12, "#1B2741", "#324367"));
        }
        else if (s != null)
        {
            Body.Children.Add(Box(Stack(Pair(WithHelp(T(Tr("目前 DPI"), 12, Muted), Setting.Dpi),
                WithHelp(T(Pick("電量  ", "电量  ", "Battery  ") + $"{s.Battery?.ToString() ?? "—"}%", 12, Glow), Setting.Battery)),
                Pair(T(s.Dpi.ToString("N0"), 34, Text, true), Row(Glyph("\uE76B", Tr("上一段"), async () => await app.Set(4, (s.Current + s.Count - 1) % s.Count)),
                Glyph("\uE76C", Tr("下一段"), async () => await app.Set(4, (s.Current + 1) % s.Count)))).Space(bottom: 8), Stages(app, true)), 11, 12, "#1B2741", "#324367"));
            Body.Children.Add(WithHelp(T(Tr("回報率  ·  Hz"), 13, Muted, true), Setting.Rate).Space(top: 12, bottom: 6));
            Body.Children.Add(Choices(Codec.Rates.Where(v => v <= s.MaxHz).ToArray(), s.Hertz, async v => await app.Set(0, Codec.RawHz(v)), Hz));
            Body.Children.Add(Ui.Toggle(Setting.Sync, "Motion Sync", "", s.Page[171] == 1, async v => await app.Set(171, v ? 1 : 0)).Space(top: 16));
        }
        Body.Children.Add(Pair(Btn(Tr("開啟完整設定"), app.Open, true, "\uE713"), Glyph("\uE7E8", Tr("結束程式"), app.Quit).Space(10)).Space(top: 18));
    }
}

public sealed class Overlay : Floating
{
    readonly DispatcherTimer timer = new() { Interval = TimeSpan.FromMilliseconds(1500) };
    readonly TextBlock value = T("", 33, Text, true), stage = T("", 13, Muted);
    [DllImport("user32.dll")] static extern int GetWindowLongW(IntPtr h, int index);
    [DllImport("user32.dll")] static extern int SetWindowLongW(IntPtr h, int index, int value);
    public Overlay()
    {
        Title = "DPI"; Width = 288; ShowActivated = false; Focusable = false;
        SourceInitialized += (_, _) =>
        {
            var hwnd = new WindowInteropHelper(this).Handle;
            SetWindowLongW(hwnd, -20, GetWindowLongW(hwnd, -20) | 0x08000000 | 0x20 | 0x80);
        };
        var center = Stack(value, stage.Space(top: 3)); center.HorizontalAlignment = HorizontalAlignment.Center;
        stage.TextAlignment = TextAlignment.Center;
        Content = Box(center, 16, 18, "#F1131929", "#526594");
        timer.Tick += (_, _) =>
        {
            timer.Stop();
            var fade = new DoubleAnimation(1, 0, TimeSpan.FromMilliseconds(360));
            fade.Completed += (_, _) => { if (!timer.IsEnabled) Hide(); };
            BeginAnimation(OpacityProperty, fade);
        };
    }
    public void Display(State? state, BluetoothMouse? ble = null)
    {
        timer.Stop();
        Title = ble != null ? Tr("剩餘電量") : "DPI";
        value.Text = ble != null ? ble.Level : state == null ? "1,600 DPI" : $"{state.Dpi:N0} DPI";
        stage.Text = ble != null ? "Bluetooth • " + Tr("剩餘電量") : state == null ? Tr("提示預覽") : Stage(state.Current + 1, state.Count);
        BeginAnimation(OpacityProperty, null);
        Opacity = 0; Show(); Position(true); Opacity = 1;
        timer.Start();
    }
}
