using System;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Markup;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Media.Imaging;
using System.Windows.Shapes;
using System.Windows.Threading;
using Microsoft.Win32;
using Path = System.IO.Path;

[assembly: AssemblyTitle(Build.Product)]
[assembly: AssemblyProduct(Build.Product)]
[assembly: AssemblyCompany("Kizaki Works")]
[assembly: AssemblyVersion(Build.Version + ".0")]
[assembly: AssemblyFileVersion(Build.Version + ".0")]

static class Build
{
#if QA
    public const string Product = "VGN Studio Installer QA";
    public const string Key = "VGNStudioInstallerQA";
    public const string Id = "{BB3FFBED-A8F4-4D90-A0DD-9A998803BC18}";
#else
    public const string Product = "VGN Studio";
    public const string Key = "VGNStudio";
    public const string Id = "{C9EF73F6-C141-4B48-A7F6-4C562C67C38C}";
#endif
    public const string Version = PackageInfo.Version;
    public static readonly string InstallKey = @"Software\Microsoft\Windows\CurrentVersion\Uninstall\" + Id + "_is1";
    public static readonly string Exe = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Programs", Product, "VGNStudio.exe");

    public static Stream Asset(string name) => typeof(Build).Assembly.GetManifestResourceStream(name) ?? throw new FileNotFoundException(name);
    public static string RegistryText(string path, string name)
    {
        using (var key = Registry.CurrentUser.OpenSubKey(path))
            return key?.GetValue(name) as string ?? "";
    }

    public static bool Running()
    {
        try
        {
            if (!Mutex.TryOpenExisting(@"Local\" + Key + ".Primary", out Mutex app)) return false;
            app.Dispose();
            return true;
        }
        catch (UnauthorizedAccessException) { return true; }
    }

    // Keep the existing app ID, shortcuts, upgrade rules and uninstaller in one engine.
    public static int Install(string options, IProgress<int> progress)
    {
        string dir = Path.Combine(Path.GetTempPath(), "VgnSetup-" + Guid.NewGuid().ToString("N"));
        string engine = Path.Combine(dir, "Install.exe");
        string meter = Path.Combine(dir, "progress.txt");
        Directory.CreateDirectory(dir);
        try
        {
            using (var input = Asset("Engine"))
            using (var output = new FileStream(engine,FileMode.CreateNew,FileAccess.Write,FileShare.None))
                input.CopyTo(output);
            progress?.Report(5);
            var start = new ProcessStartInfo(engine, options + " /VERYSILENT /SUPPRESSMSGBOXES /SP- /NORESTART")
            {
                WorkingDirectory = dir, UseShellExecute = false, CreateNoWindow = true
            };
            using (var proc = Process.Start(start))
            {
                int last = -1;
                while (!proc.WaitForExit(85))
                {
                    if (progress == null || !File.Exists(meter)) continue;
                    try
                    {
                        if (int.TryParse(File.ReadAllText(meter), out int pct) && pct > last && pct <= 100)
                        {
                            last = pct;
                            progress.Report(5 + pct * 90 / 100);
                        }
                    }
                    catch (IOException) { }
                }
                return proc.ExitCode;
            }
        }
        finally
        {
            try { File.Delete(meter); File.Delete(engine); Directory.Delete(dir); }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }
    }

    [STAThread]
    public static int Main(string[] args)
    {
        bool silent = args.Any(a => a.Equals("/VERYSILENT",StringComparison.OrdinalIgnoreCase) || a.Equals("/SILENT",StringComparison.OrdinalIgnoreCase));
        try
        {
            if (silent)
            {
                if (Running()) return 2;
                if (!args.Any(a => a.StartsWith("/LANG=",StringComparison.OrdinalIgnoreCase)))
                    args = args.Concat(new[]{"/LANG="+StudioSetup.PreferredLanguage()}).ToArray();
                // Forward the automation switches used by the per-user setup and QA checks.
                string[] allowed = {"/LANG=", "/TASKS=", "/MERGETASKS=", "/LOG=", "/SAVEINF="};
                var options = args.Where(a => allowed.Any(p => a.StartsWith(p,StringComparison.OrdinalIgnoreCase)))
                    .Where(a => !a.Contains("\"") && !a.EndsWith("\\",StringComparison.Ordinal))
                    .Select(a => "\"" + a + "\"");
                return Install(string.Join(" ", options), null);
            }
            var app = new Application();
            var ui = new StudioSetup();
            return app.Run(ui.Window);
        }
        catch (Exception error)
        {
            if (!silent) MessageBox.Show(StudioSetup.StartError() + Environment.NewLine + error.GetType().Name, Product);
            return 1;
        }
    }
}

sealed class StudioSetup
{
    public readonly Window Window;
    enum Step { Ready, Working, Done, Failed }
    Step state;
    static readonly string[] Codes = {"zhTW", "zhCN", "en"};
    public static string PreferredLanguage()
    {
        var saved = Build.RegistryText(@"Software\Kizaki Works\" + Build.Key, "Language");
        if (Codes.Contains(saved)) return saved;
        var culture = CultureInfo.CurrentUICulture;
        if (culture.TwoLetterISOLanguageName != "zh") return "en";
        return new[] {"zh-CN","zh-SG","zh-Hans"}.Contains(culture.Name) ? "zhCN" : "zhTW";
    }
    public static string StartError()
    {
        string code = PreferredLanguage();
        return code == "zhTW" ? "無法啟動安裝程式，請重新下載安裝檔。" :
               code == "zhCN" ? "无法启动安装程序，请重新下载安装包。" :
               "Setup could not start. Download a fresh installer.";
    }
    string language = PreferredLanguage();
    readonly string previous = Build.RegistryText(Build.InstallKey, "DisplayVersion");
    bool IsUpdate => previous != "" && previous != Build.Version;
    bool IsRepair => previous == Build.Version;
    bool IsOlder => Version.TryParse(previous, out var old) && old > Version.Parse(Build.Version);
    readonly DispatcherTimer watcher = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(700) };
    bool blocked;
    int reason;
    T Get<T>(string name) where T : FrameworkElement => (T)Window.FindName(name);
    string L(string tw, string cn, string en) => language == "en" ? en : language == "zhCN" ? cn : tw;
    void Text(string name,string value) => Get<TextBlock>(name).Text = value;
    void Show(string name,bool show) => Get<FrameworkElement>(name).Visibility = show ? Visibility.Visible : Visibility.Collapsed;
    void Label(string name,string value)
    {
        var element = Get<FrameworkElement>(name);
        AutomationProperties.SetName(element,value);
        element.ToolTip = value;
    }

    public StudioSetup()
    {
        using (var stream=Build.Asset("View")) Window=(Window)XamlReader.Load(stream);
        Window.Title = Build.Product + " Setup";
        Window.Width = Math.Min(856, Math.Min(SystemParameters.WorkArea.Width-12,(SystemParameters.WorkArea.Height-12)*856/552));
        Window.Height = Window.Width*552/856;
        using (var file=Build.Asset("Art"))
        {
            var image=new BitmapImage();
            image.BeginInit();image.CacheOption=BitmapCacheOption.OnLoad;image.StreamSource=file;image.EndInit();image.Freeze();
            Get<Image>("Dragonfly").Source=image;
            Window.Icon=image;
        }
        using (var reader = new StreamReader(Build.Asset("License")))
            Get<TextBox>("LicenseText").Text = reader.ReadToEnd();
        DrawOrbits(Get<Canvas>("Orbits"));
        Text("Version","v"+Build.Version);
        Get<CheckBox>("Desktop").IsChecked = File.Exists(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory),Build.Product+".lnk"));
        var login=Build.RegistryText(@"Software\Microsoft\Windows\CurrentVersion\Run",Build.Key);
        Get<CheckBox>("Startup").IsChecked = login.StartsWith("\"") && login.EndsWith("\\VGNStudio.exe\" --tray",StringComparison.OrdinalIgnoreCase);
        Get<Button>("Minimize").Click+=(_,e)=>Window.WindowState=WindowState.Minimized;
        Get<Button>("Dismiss").Click+=(_,e)=>Window.Close();
        foreach (var code in Codes)
            Get<Button>(code).Click += (_, e) => { language = code; Render(); };
        Get<Button>("Action").Click+=async (_,e)=>await Primary();
        Get<Button>("Secondary").Click+=(_,e)=>{
            if (state==Step.Done) Window.Close();
            else if (state==Step.Failed) {state=Step.Ready;Render();}
            else Terms(true);
        };
        Get<Button>("Back").Click+=(_,e)=>Terms(false);
        Window.Closing+=(_,e)=>e.Cancel=state==Step.Working;
        Window.Closed+=(_,e)=>watcher.Stop();
        Window.PreviewKeyDown+=(_,e)=>{
            if(e.Key!=Key.Escape)return;
            if(Get<Grid>("License").Visibility==Visibility.Visible) Terms(false);
            else if (state!=Step.Working) Window.Close();
            e.Handled=true;
        };
        Window.MouseLeftButtonDown+=(_,e)=>{
            if(e.LeftButton==MouseButtonState.Pressed && (e.GetPosition(Window).Y<56 || Get<Grid>("Artwork").IsMouseOver))Window.DragMove();
        };
        blocked=Build.Running();
        watcher.Tick+=(_,e)=>{
            if(state!=Step.Ready)return;
            bool active=Build.Running();
            if(active!=blocked){blocked=active;Render();}
        };
        watcher.Start();
        Render();
    }

    void Terms(bool open)
    {
        Show("License",open);
        Get<Grid>("Page").IsEnabled=!open;
        foreach(var n in new[]{"zhTW","zhCN","en","Minimize","Dismiss"}) Get<Button>(n).IsEnabled=!open;
        Get<Button>("Action").IsDefault=!open;
        Get<Button>("Back").IsDefault=open;
        if(open) { Get<TextBox>("LicenseText").ScrollToHome();Get<Button>("Back").Focus(); }
        else Get<Button>("Secondary").Focus();
    }

    static void DrawOrbits(Canvas canvas)
    {
        // Fine polar scale around the dragonfly, drawn in DIPs for sharp high-DPI rendering.
        var random=new Random(42);
        for(int i=0;i<140;i++)
        {
            double size= i%9==0?2.2:1.1;
            var dot=new Ellipse { Width=size, Height=size, Fill=Brushes.LightSkyBlue, Opacity=.12+random.NextDouble()*.55 };
            Canvas.SetLeft(dot,random.Next(0,352));Canvas.SetTop(dot,random.Next(0,518));
            canvas.Children.Add(dot);
        }
        for(int i=0;i<180;i++)
        {
            double angle=i*Math.PI/90.0;
            double c=Math.Cos(angle),s=Math.Sin(angle);
            double r=i%15==0?165:i%5==0?160:156;
            var line=new Line{X1=176+153*c,Y1=217+153*s,X2=176+r*c,Y2=217+r*s,
                Stroke=Brushes.LightSkyBlue,StrokeThickness=i%15==0?1.5:.8,Opacity=i%5==0?.75:.35};
            canvas.Children.Add(line);
        }
        foreach(int r in new[]{174,198,226,263})
        {
            var ring=new Ellipse{Width=r*2,Height=r*2,Stroke=Brushes.CornflowerBlue,Opacity=.24,StrokeThickness=.8};
            Canvas.SetLeft(ring,176-r);Canvas.SetTop(ring,217-r);
            canvas.Children.Add(ring);
        }
    }

    void Render()
    {
        bool ready=state==Step.Ready, busy=state==Step.Working, done=state==Step.Done;
        foreach (var code in Codes)
        {
            var choice = Get<Button>(code);
            choice.Background = code == language ? (Brush)Window.FindResource("Accent") : Brushes.Transparent;
            choice.Foreground = code == language ? Brushes.White : Brushes.LightSteelBlue;
            choice.IsEnabled = ready && Get<Grid>("License").Visibility != Visibility.Visible;
        }
        Window.Title = Build.Product + (language=="en" ? " Setup" : language=="zhCN" ? " 安装程序" : " 安裝程式");
        Label("Minimize", L("最小化","最小化","Minimize"));Label("Dismiss",L("關閉","关闭","Close"));
        Get<Button>("Back").Content=L("返回","返回","Back");
        Get<Button>("Dismiss").IsEnabled=!busy;
        Show("Options",ready);Show("Activity",!ready);Show("Footer",!busy);
        Get<Button>("Action").IsEnabled = !ready || (!blocked && !IsOlder);
        if(ready)
        {
            Text("Heading",IsRepair?L("重新安裝 VGN Studio","重新安装 VGN Studio","Reinstall VGN Studio"):IsUpdate?L("更新 VGN Studio","更新 VGN Studio","Update VGN Studio"):L("安裝 VGN Studio","安装 VGN Studio","Install VGN Studio"));
            Text("Intro",previous==""?L("設定 Dragonfly 3 Master 的 DPI、回報率與感測器，\n隨時從系統匣切換。","设置 Dragonfly 3 Master 的 DPI、回报率和传感器，\n随时从系统托盘切换。","Set up your Dragonfly 3 Master and switch DPI right from the system tray."):
                L("目前版本 v"+previous+"。安裝後會保留你的偏好設定與滑鼠備份。","当前版本 v"+previous+"。安装后将保留偏好设置和鼠标备份。","Installed version: "+previous+". Your preferences and mouse backups will be kept."));
            Text("DesktopTitle",L("建立桌面捷徑","创建桌面快捷方式","Create a desktop shortcut"));
            Text("DesktopNote",L("從桌面直接開啟 VGN Studio","从桌面直接打开 VGN Studio","Open VGN Studio from the desktop"));
            Text("StartupTitle",L("登入時自動啟動","登录时自动启动","Start when I sign in"));
            Text("StartupNote",L("在系統匣待命，不開啟主視窗","在系统托盘运行，不打开主窗口","Run in the system tray without opening a window"));
            foreach(var n in new[]{"Desktop","Startup"}) AutomationProperties.SetName(Get<CheckBox>(n),Get<TextBlock>(n+"Title").Text);
            Text("Hint", IsOlder?L("已安裝較新版本。請使用最新的安裝檔。","已安装较新版本。请使用最新的安装包。","A newer version is installed. Use the latest installer."):
                blocked?L("請在系統匣右鍵點選蜻蜓圖示，選「結束 VGN Studio」。","请右键单击系统托盘的蜻蜓图标，选择“退出 VGN Studio”。","Quit VGN Studio from the system tray to continue. Your options will be kept."):
                L("僅安裝在目前的 Windows 帳戶，無須管理員權限。","仅为当前 Windows 账户安装，无需管理员权限。","Installs for your account only. No administrator access is needed."));
            Get<TextBlock>("Hint").Foreground=blocked||IsOlder?Brushes.Wheat:Brushes.LightSteelBlue;
            Text("ActionText",IsOlder?L("無法降版","无法降级","Downgrade unavailable"):blocked?L("等待程式結束","等待程序退出","Waiting for VGN Studio"):IsRepair?L("重新安裝","重新安装","Reinstall"):IsUpdate?L("立即更新","立即更新","Update now"):L("開始安裝","开始安装","Install now"));
            Get<Button>("Secondary").Content=L("檢視 MIT 授權條款","查看 MIT 许可协议","View MIT license");
        }
        else
        {
            Text("ActivityIcon",busy?"\uE896":done?"\uE73E":"\uE7BA");
            Get<TextBlock>("ActivityIcon").Foreground=busy?Brushes.LightSkyBlue:done?Brushes.Aquamarine:Brushes.Wheat;
            Text("ActivityTitle",busy?L("正在安裝","正在安装","Installing VGN Studio"):done?L("安裝完成","安装完成","All set"):L("安裝未完成","安装未完成","Setup did not finish"));
            Text("ActivityBody",busy?L("正在準備 VGN Studio，請稍候。","正在准备 VGN Studio，请稍候。","Setting up VGN Studio for your account."):
                done?L("開啟 VGN Studio 後，單擊系統匣的蜻蜓圖示，就能隨時切換 DPI。","打开 VGN Studio 后，单击系统托盘的蜻蜓图标即可切换 DPI。","Once VGN Studio is open, click the dragonfly in the system tray to switch DPI."):
                reason==2?L("請先從系統匣結束 VGN Studio，再試一次。","请先从系统托盘退出 VGN Studio，然后重试。","Quit VGN Studio from the system tray, then try again."):
                L("請確認磁碟空間和安裝檔完整性，再試一次。錯誤碼 "+reason,"请检查磁盘空间和安装包，然后重试。错误代码 "+reason,"Check available space and the setup file, then retry. Error code "+reason));
            Show("Meter",busy);Show("Total",busy);
            Text("ActionText",done?L("開啟 VGN Studio","打开 VGN Studio","Open VGN Studio"):L("重試","重试","Retry"));
            Get<Button>("Secondary").Content=done?L("稍後開啟","稍后打开","Open later"):L("返回安裝選項","返回安装选项","Back to options");
        }
        AutomationProperties.SetName(Get<Button>("Action"),Get<TextBlock>("ActionText").Text);
    }

    void Progress(int value)
    {
        if(state!=Step.Working) return;
        Text("Total", value+"%");
        var bar=Get<Border>("Amount");
        double width=386.0*value/100;
        bar.BeginAnimation(FrameworkElement.WidthProperty,null);
        if(SystemParameters.ClientAreaAnimation)
            bar.BeginAnimation(FrameworkElement.WidthProperty,new DoubleAnimation(bar.ActualWidth,width,TimeSpan.FromMilliseconds(110)));
        else bar.Width=width;
    }

    async Task Primary()
    {
        if(state==Step.Working)return;
        if(state==Step.Done)
        {
            try { Process.Start(new ProcessStartInfo(Build.Exe){WorkingDirectory=Path.GetDirectoryName(Build.Exe)});Window.Close(); }
            catch { Text("ActivityBody",L("請從開始功能表開啟 VGN Studio。","请从开始菜单打开 VGN Studio。","Open VGN Studio from the Start menu.")); }
            return;
        }
        if(Build.Running() || IsOlder) {blocked=Build.Running();state=Step.Ready;Render();return;}
        var flags="/LANG="+language+" /TASKS="+
            (Get<CheckBox>("Desktop").IsChecked==true?"desktop":"!desktop")+","+
            (Get<CheckBox>("Startup").IsChecked==true?"startup":"!startup");
        state=Step.Working; Render();Progress(0);
        try
        {
            var progress=new System.Progress<int>(Progress);
            reason=await Task.Run(()=>Build.Install(flags,progress));
            if(reason==0 && (!File.Exists(Build.Exe) || Build.RegistryText(Build.InstallKey,"DisplayVersion")!=Build.Version))
                reason=11;
        }
        catch {reason=12;}
        state=reason==0?Step.Done:Step.Failed;
        Render();
    }
}
