global using System;
global using System.IO;
global using System.Linq;
global using System.Windows;
global using System.Windows.Controls;
global using System.Windows.Media;
global using System.Windows.Threading;
global using System.Threading.Tasks;
global using Vgn;
using System.Text.Json;
using System.Threading;
using System.Diagnostics;
using Forms = System.Windows.Forms;

namespace Studio;

public partial class MouseArt : Viewbox { public MouseArt() => InitializeComponent(); }

public partial class App : Application
{
    static readonly string Home = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "VGN Studio");
    public static readonly string Backups = Path.Combine(Home, "Backups");
    public class Options
    {
        public bool Hud { get; set; } = true;
        public bool ToTray { get; set; } = true;
    }
    static string SettingsPath => Path.Combine(Home, "preferences.json");
    public Options Prefs = new();
    const string RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run";
    public bool StartOnLogin
    {
        get
        {
            try
            {
                using var key = Microsoft.Win32.Registry.CurrentUser.OpenSubKey(RunKey);
                return key?.GetValue("VGNStudio") is string cmd && cmd == $"\"{Environment.ProcessPath}\" --tray";
            }
            catch { return false; }
        }
        set
        {
            try
            {
                using var key = Microsoft.Win32.Registry.CurrentUser.CreateSubKey(RunKey);
                if (value) key.SetValue("VGNStudio", $"\"{Environment.ProcessPath}\" --tray");
                else if (StartOnLogin) key.DeleteValue("VGNStudio", false);
            }
            catch { Notice("無法更新登入啟動設定"); }
        }
    }
    public void Save()
    {
        try { Directory.CreateDirectory(Home); File.WriteAllText(SettingsPath, JsonSerializer.Serialize(Prefs)); }
        catch { Notice("偏好設定未儲存，請檢查資料夾權限"); }
    }
    public State? Data { get; private set; }
#if DEBUG
    public bool Demo { get; private set; }
#endif
    string rawStatus = "正在尋找滑鼠…";
    public string Status => Tr(rawStatus);
    public bool Busy { get; private set; }
    public bool Exiting { get; private set; }
    readonly MouseMonitor monitor = new();
    public BluetoothMouse? Bluetooth { get; private set; }
    Forms.NotifyIcon? tray;
    readonly DispatcherTimer timer = new();
    readonly DispatcherTimer messageTimer = new() { Interval = TimeSpan.FromSeconds(4) };
    public Shell DashboardWindow = null!;
    public Quick Quick = null!;
    readonly Overlay hud = new();
    Mutex? mutex;
    EventWaitHandle? activate;
    RegisteredWaitHandle? wait;
    int tick;

    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);
#if DEBUG
        if (e.Args.FirstOrDefault() == "--snapshots")
        {
            if (e.Args.Length > 2) Locale.Set(e.Args[2], false);
            Snapshots(e.Args[1]);
            Shutdown();
            return;
        }
#endif
        activate = new EventWaitHandle(false, EventResetMode.AutoReset, @"Local\VgnStudio.Open");
        mutex = new Mutex(true, @"Local\VgnStudio.Primary", out bool first);
        if (!first) { if (!e.Args.Contains("--tray")) activate.Set(); Shutdown(); return; }
        wait = ThreadPool.RegisterWaitForSingleObject(activate, (_, _) => Dispatcher.BeginInvoke(Open), null, -1, false);
        try { Prefs = JsonSerializer.Deserialize<Options>(File.ReadAllText(SettingsPath)) ?? new(); } catch { }
        DashboardWindow = new Shell(this);
        Quick = new Quick(this);
        MainWindow = DashboardWindow;
        var menu = new Forms.ContextMenuStrip();
        menu.Items.Add(Tr("開啟 VGN Studio"), null, (_, _) => Open());
        menu.Items.Add(Tr("重新讀取"), null, async (_, _) => await Poll(true));
        menu.Items.Add(new Forms.ToolStripSeparator());
        menu.Items.Add(Tr("結束 VGN Studio"), null, (_, _) => Quit());
        tray = new Forms.NotifyIcon
        {
            Icon = new System.Drawing.Icon(GetResourceStream(new Uri("Studio.ico", UriKind.Relative)).Stream),
            Text = "VGN Studio",
            ContextMenuStrip = menu,
            Visible = true
        };
        tray.MouseClick += (_, a) =>
        {
            if (a.Button == Forms.MouseButtons.Left) Quick.Toggle();
        };
        messageTimer.Tick += (_, _) => { messageTimer.Stop(); DashboardWindow.Message.Text = ""; };
        timer.Tick += async (_, _) => await Poll();
        SetInterval();
#if DEBUG
        if (e.Args.Contains("--smoke")) { _ = Smoke(e.Args.Last()); return; }
#endif
        if (!e.Args.Contains("--tray")) Open();
        timer.Start();
        _ = Poll(true);
    }

    public void ChangeLanguage(string language)
    {
        if (language == Code || Busy) return;
        bool saved = Locale.Set(language);
        DashboardWindow.Message.Text = "";
        if (tray?.ContextMenuStrip is { } menu)
        {
            menu.Items[0].Text = Tr("開啟 VGN Studio");
            menu.Items[1].Text = Tr("重新讀取");
            menu.Items[3].Text = Tr("結束 VGN Studio");
        }
        Update(Data, rawStatus, true, Bluetooth);
        if (hud.IsVisible) Preview();
        if (!saved) Notice(Pick("語言設定未儲存", "语言设置未保存", "Could not save the language."));
    }

    public void Open()
    {
        Quick.Hide();
        DashboardWindow.Show();
        if (DashboardWindow.WindowState == WindowState.Minimized) DashboardWindow.WindowState = WindowState.Normal;
        DashboardWindow.Activate();
    }
    public void Quit()
    {
        if (Busy) { Open(); Notice("正在驗證設定，請稍後再結束"); return; }
        Exiting = true;
        timer.Stop();
        if (tray != null) { tray.Visible = false; tray.ContextMenuStrip?.Dispose(); tray.Dispose(); }
        monitor.Dispose();
        wait?.Unregister(null);
        activate?.Dispose();
        mutex?.Dispose();
        Shutdown();
    }
    void SetInterval() => timer.Interval = TimeSpan.FromMilliseconds(Data == null ? 2000 : 500);
    public void Notice(string msg)
    {
        DashboardWindow.Message.Text = Tr(msg);
        messageTimer.Stop(); messageTimer.Start();
    }
    public void Preview() => hud.Display(Data, Bluetooth);
    bool polling;
    async Task Poll(bool full = false)
    {
        if (polling || Busy || Exiting) return;
#if DEBUG
        if (Demo) return;
#endif
        polling = true;
        try
        {
            var last = Data;
            bool reload = last == null || full || ++tick % 60 == 0;
            var (next, ble) = await Task.Run(() => monitor.Poll(last, reload));
            if (Exiting) { monitor.Dispose(); return; }
            Update(next, ble == null ? "已連線" : "藍牙已連線", full, ble);
        }
        catch (Exception e) { Disconnect(e); }
        finally { polling = false; SetInterval(); }
    }
    void Disconnect(Exception e)
    {
        monitor.Dispose();
        if (Exiting) return;
        string msg = e is OperationCanceledException ? "裝置未回應，正在重試" :
                   e is InvalidDataException || e is IOException && e.Message.Length < 32 ? e.Message : "無法讀取裝置，正在重試";
        Update(null, msg);
    }
    void Update(State? next, string status, bool force = false, BluetoothMouse? ble = null)
    {
        State? old = Data;
        bool changed = force || Bluetooth?.MousePath != ble?.MousePath || Bluetooth?.Battery != ble?.Battery ||
            status != rawStatus || old?.Pid != next?.Pid || old?.Type != next?.Type || old?.Profile != next?.Profile ||
            old?.Battery != next?.Battery || old?.Charging != next?.Charging ||
            (old != null && next != null && !old.Page.SequenceEqual(next.Page));
        bool dpiChange = old != null && next != null && old.Pid == next.Pid && (old.Current != next.Current || old.Dpi != next.Dpi);
        if ((Bluetooth?.MousePath != ble?.MousePath || old?.Pid != next?.Pid) && hud.IsVisible) hud.Hide();
        Data = next; Bluetooth = ble; rawStatus = status;
        if (!changed) return;
        if (tray != null) tray.Text = ble != null ? $"VGN Studio • {Status} • {ble.Level}" :
            next == null ? Tr("VGN Studio • 等待滑鼠") : $"VGN Studio • {Tr(next.Connection)} • {next.Dpi:N0} DPI • {next.Battery?.ToString() ?? "—"}%";
        DashboardWindow.Render(); Quick.Render();
        if (dpiChange && Prefs.Hud) Preview();
    }
    public async Task Rescan()
    {
        if (Busy || polling) return;
#if DEBUG
        if (Demo) { Demo = false; Data = null; }
#endif
        monitor.Dispose();
        await Poll(true);
    }
#if DEBUG
    static State Sample()
    {
        byte[] page = Enumerable.Range(0, 256).Select(i => (byte)(i % 2 == 0 ? 0 : 85)).ToArray();
        foreach (var (addr, val) in new (int, int)[] { (0, 1), (2, 6), (4, 1), (10, 1), (171, 1), (173, 6), (175, 0), (177, 0), (189, 0), (191, 0), (225, 0) })
            Codec.Record((byte)val).CopyTo(page, addr);
        int[] values = [400, 800, 1600, 2400, 3200, 6400, 8000, 16000];
        string[] colors = ["FF677E", "57E1F5", "6C91FF", "A88BFF", "F4AC66", "6AE2AE", "FA77EE", "FFCC55"];
        for (int i = 0; i < 8; i++)
        {
            Codec.Dpi(values[i], values[i]).CopyTo(page, 12 + 4 * i);
            Codec.Record(Convert.FromHexString(colors[i])).CopyTo(page, 44 + 4 * i);
        }
        return new State(0x1a05, 5, page, 78, false);
    }
    void TryDemo()
    {
        if (Busy || polling || Data != null) { Notice("正在連線，請稍後再試"); return; }
        monitor.Dispose();
        Demo = true;
        Update(Sample(), "模擬模式", true);
    }
#endif
    public void Backup(State s)
    {
#if DEBUG
        if (Demo) return;
#endif
        s.Validate();
        Directory.CreateDirectory(Backups);
        string path = Path.Combine(Backups, $"vgn-backup-{DateTime.Now:yyyyMMdd-HHmmss}-{Guid.NewGuid():N}.json");
        var backup = new
        {
            formatVersion = 1,
            createdAt = DateTime.UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'"),
            product = "Dragonfly 3 Master",
            vendorID = 0x391d,
            productID = s.Pid,
            cid = 118,
            mid = 43,
            linkType = s.Type,
            flashHex = Convert.ToHexStringLower(s.Page)
        };
        using var f = File.Open(path, FileMode.CreateNew, FileAccess.Write, FileShare.None);
        JsonSerializer.Serialize(f, backup);
        f.Flush(true);
    }
    public async void OpenBackups(bool save)
    {
        if (save)
        {
            if (Busy || Data == null) return;
#if DEBUG
            if (Demo) { Notice("預覽已更新，未寫入滑鼠"); return; }
#endif
            Busy = true;
            DashboardWindow.Body.IsEnabled = Quick.Body.IsEnabled = false;
            try
            {
                while (polling) await Task.Delay(25);
                var active = monitor.Session ?? throw new IOException("連線已中斷");
                Notice("備份並驗證中…");
                var snapshot = await Task.Run(active.ReadForBackup);
                Update(snapshot, "已連線", true);
                try { Backup(snapshot); }
                catch { Notice("無法存取本機備份資料夾"); return; }
                Notice("已儲存 256 位元組設定備份");
            }
            catch (Exception e)
            {
                Disconnect(e);
                Notice("備份失敗，請重新讀取");
                return;
            }
            finally { Busy = false; DashboardWindow.Body.IsEnabled = Quick.Body.IsEnabled = true; SetInterval(); }
        }
        try
        {
            Directory.CreateDirectory(Backups);
            Process.Start(new ProcessStartInfo(Backups) { UseShellExecute = true });
        }
        catch { Notice("無法存取本機備份資料夾"); }
    }
    public Task Set(int addr, int value) => Change(addr, Codec.Record((byte)value));
    public async Task Change(int addr, byte[] value)
    {
        if (Busy || Data == null) return;
        State expected = Data;
        Busy = true;
        DashboardWindow.Body.IsEnabled = Quick.Body.IsEnabled = false;
        try
        {
            while (polling) await Task.Delay(25);
#if DEBUG
            if (Demo)
            {
                byte[] page = expected.Page.ToArray();
                value.CopyTo(page, addr);
                var sample = expected with { Page = page };
                sample.Validate();
                Update(sample, "模擬模式", true);
                Notice("預覽已更新，未寫入滑鼠");
            }
            else
#endif
            {
                var active = monitor.Session ?? throw new IOException("連線已中斷");
                Notice("備份並驗證中…");
                var result = await Task.Run(() => active.Change(expected, addr, value, Backup));
                Update(result, "已連線", true);
                Notice("設定已讀回確認");
            }
        }
        catch (Exception e)
        {
            Disconnect(e);
            Open();
            Notice("設定未確認，請重新讀取");
        }
        finally { Busy = false; DashboardWindow.Body.IsEnabled = Quick.Body.IsEnabled = true; SetInterval(); }
    }
}
