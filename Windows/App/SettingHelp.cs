using System.Windows.Automation;
using System.Windows.Controls.Primitives;
using System.Windows.Documents;
using System.Windows.Input;

namespace Studio;

internal sealed class HelpButton : Button
{
    readonly SettingHelp help;
    readonly DispatcherTimer delay = new() { Interval = TimeSpan.FromMilliseconds(220) };
    Popup? popup;
    Window? owner;
    static HelpButton? active;

    public HelpButton(Setting setting)
    {
        help = SettingHelp.For(setting);
        Style = (Style)Application.Current.FindResource("HelpButton");
        VerticalAlignment = VerticalAlignment.Center;
        AutomationProperties.SetAutomationId(this, $"Help.{setting}");
        AutomationProperties.SetName(this, Pick("說明", "说明", "Help") + " · " + help.Title);
        AutomationProperties.SetHelpText(this, help.Description + " " + help.Advice);
        delay.Tick += (_, _) => ShowHelp();
        MouseEnter += (_, _) => delay.Start();
        MouseLeave += (_, _) => Dismiss();
        GotKeyboardFocus += (_, _) => { if (Keyboard.FocusedElement == this) ShowHelp(); };
        LostKeyboardFocus += (_, _) => Dismiss();
        Click += (_, _) => ShowHelp();
        Unloaded += (_, _) => Dismiss();
        IsVisibleChanged += (_, _) => { if (!IsVisible) Dismiss(); };
    }

    internal Border Card()
    {
        var title = T(help.Title, 15, Text, true);
        title.TextWrapping = TextWrapping.Wrap;
        var detail = T(help.Description, 13, "#CCD7EF").Space(top: 8, bottom: 12);
        detail.TextWrapping = TextWrapping.Wrap;
        detail.LineHeight = 20;
        var advice = T(help.Advice, 13, "#FFDA96", true);
        advice.TextWrapping = TextWrapping.Wrap;
        advice.LineHeight = 19;
        var bulb = Ui.Icon("\uEA80", 15, "#FFCC77").Space(right: 8, top: 2);
        bulb.VerticalAlignment = VerticalAlignment.Top;
        DockPanel.SetDock(bulb, Dock.Left);
        var tip = new DockPanel { Children = { bulb, advice } };
        var card = Box(Stack(title, detail, Box(tip, 10, 9, "#302B26", "#534433")), 15, 14, "#161F33", "#566C9A");
        card.Width = 310;
        TextElement.SetFontFamily(card, new FontFamily("Segoe UI Variable Text, Microsoft JhengHei UI"));
        return card;
    }

    void ShowHelp()
    {
        delay.Stop();
        if (!IsVisible || !IsEnabled || active == this) return;
        active?.Dismiss();
        owner = Window.GetWindow(this);
        if (owner == null) return;
        owner.Deactivated += HideFromOwner;
        owner.LocationChanged += HideFromOwner;
        owner.PreviewMouseWheel += HideFromOwner;
        owner.PreviewKeyDown += Escape;
        active = this;
        popup ??= new Popup
        {
            PlacementTarget = this, Placement = PlacementMode.Bottom, HorizontalOffset = -12,
            VerticalOffset = 4, AllowsTransparency = true, IsHitTestVisible = false,
            PopupAnimation = PopupAnimation.Fade, Child = Card()
        };
        popup.IsOpen = true;
    }

    void HideFromOwner(object? sender, EventArgs e) => Dismiss();

    internal static void Escape(object sender, KeyEventArgs e)
    {
        if (e.Key != Key.Escape || active == null || active.owner != sender) return;
        active.Dismiss();
        e.Handled = true;
    }

    void Dismiss()
    {
        delay.Stop();
        if (active != this || owner == null) return;
        owner.Deactivated -= HideFromOwner;
        owner.LocationChanged -= HideFromOwner;
        owner.PreviewMouseWheel -= HideFromOwner;
        owner.PreviewKeyDown -= Escape;
        owner = null;
        active = null;
        popup!.IsOpen = false;
    }
}

internal enum Setting
{
    Language, Dpi, StageCount, X, Y, Color, Rate, Lift, Sleep, Sync, Straight,
    Ripple, Fps, Battery, Tray, Login, Overlay, Backup
}

internal sealed record SettingHelp(string Title, string Description, string Advice)
{
    public static SettingHelp For(Setting setting) => setting switch
    {
        Setting.Language => new(Tr("語言"),
            Pick("主視窗、系統匣和 DPI 提示會一起切換語言。", "主窗口、系统托盘和 DPI 提示会一起切换语言。", "Changes the language of the main window, tray and DPI overlay together."),
            Pick("選常用的語言即可，程式會記住你的選擇。", "选择常用语言即可，程序会记住你的选择。", "Choose your preferred language. Studio remembers it.")),
        Setting.Dpi => new(Pick("DPI 與靈敏度", "DPI 与灵敏度", "DPI and sensitivity"),
            Pick("手移動相同距離時，DPI 越高，游標就走得越遠。每個段位可以存一組不同的靈敏度。", "手移动相同距离时，DPI 越高，光标就走得越远。每个档位可以保存一组不同的灵敏度。", "Higher DPI moves the pointer farther for the same hand movement. Each stage stores a different sensitivity."),
            Pick("先試 1,200 DPI。太快就降到 800，太慢就提高到 1,600。", "先试 1,200 DPI。太快就降到 800，太慢就提高到 1,600。", "Start at 1,200 DPI. Try 800 if it feels fast or 1,600 if it feels slow.")),
        Setting.StageCount => new(Tr("啟用段數"),
            Pick("按滑鼠的 DPI 鍵時，只會在啟用的段位間循環。最多可用 8 段。", "按鼠标的 DPI 键时，只会在启用的档位间循环。最多可用 8 档。", "The mouse’s DPI button cycles through the enabled stages, up to eight."),
            Pick("保留常用的 2～3 段就好。減少段數前，先切到要保留的段位。", "保留常用的 2～3 档即可。减少档位前，先切到要保留的档位。", "Keep two or three favorites. Switch to a stage you want to keep before reducing the count.")),
        Setting.X => new(Tr("X 軸") + " DPI",
            Pick("控制游標左右移動的距離。提高這個值，手腕左右移動的幅度就可以小一點。", "控制光标左右移动的距离。提高这个值，手腕左右移动的幅度就可以小一些。", "Controls horizontal movement. A higher value lets you cross the screen with a shorter sideways motion."),
            Pick("先與 Y 軸設成相同數值，例如 1,200 DPI。", "先与 Y 轴设为相同数值，例如 1,200 DPI。", "Start with the same value as Y, such as 1,200 DPI.")),
        Setting.Y => new(Tr("Y 軸") + " DPI",
            Pick("控制游標上下移動的距離。只調整這個值，左右移動的速度會維持原樣。", "控制光标上下移动的距离。只调整这个值，左右移动的速度会保持不变。", "Controls vertical movement. Changing Y leaves horizontal movement unchanged."),
            Pick("先與 X 軸設成相同數值。上下容易移過頭時，再稍微調低。", "先与 X 轴设为相同数值。上下容易移过头时，再略微调低。", "Match X first. Lower Y slightly if you often overshoot vertically.")),
        Setting.Color => new(Tr("色碼"),
            Pick("顏色用來辨識各個 DPI 段位。可以點選色票，也可以輸入六位色碼。", "颜色用来区分各个 DPI 档位。可以点击色块，也可以输入六位色值。", "Colors distinguish DPI stages. Pick a swatch or enter a six-digit hex color."),
            Pick("常用段可選藍色 #45DEF5，高速段選橘色 #FFAA53。", "常用档可选蓝色 #45DEF5，高速档选橙色 #FFAA53。", "Try blue #45DEF5 for everyday use and orange #FFAA53 for a faster stage.")),
        Setting.Rate => new(Tr("回報率") + " (Hz)",
            Pick("滑鼠每秒把位置傳給電腦的次數。1K 代表每秒 1,000 次。提高回報率會縮短回報間隔，也會增加耗電量。", "鼠标每秒向电脑报告位置的次数。1K 代表每秒 1,000 次。提高回报率会缩短报告间隔，也会增加耗电量。", "How often the mouse reports its position. 1K means 1,000 times a second. Higher rates shorten the interval and use more battery."),
            Pick("日常和遊戲先用 1K。想延長續航可試 500 Hz。", "日常和游戏先用 1K。想延长续航可试 500 Hz。", "Start at 1K for everyday use and gaming. Try 500 Hz for longer battery life.")),
        Setting.Lift => new(Tr("抬升高度") + " (LOD)",
            Pick("滑鼠抬離滑鼠墊多高時，感測器會停止追蹤。設得越低，抬起滑鼠放回中央時，游標越不容易跟著跑。", "鼠标抬离鼠标垫多高时，传感器会停止追踪。设得越低，抬起鼠标放回中央时，光标越不容易跟着移动。", "How far you can lift the mouse before it stops tracking. A lower setting helps keep the pointer still when you lift and reposition the mouse."),
            Pick("先用 1 mm。若正常滑動時游標偶爾停住，再試 2 mm。", "先用 1 mm。如果正常滑动时光标偶尔停住，再试 2 mm。", "Start at 1 mm. Try 2 mm if the pointer occasionally stops during normal movement.")),
        Setting.Sleep => new(Tr("閒置休眠"),
            Pick("滑鼠放著多久不動就會進入省電狀態。時間越短越省電，但喚醒時可能會稍微停頓。", "鼠标静置多久后进入省电状态。时间越短越省电，但唤醒时可能会略有停顿。", "Sets how long the mouse waits before sleeping. A shorter delay saves power, but waking can cause a brief pause."),
            Pick("先設 1 分鐘。常在閱讀後等滑鼠喚醒，可延長到 5 分鐘。", "先设为 1 分钟。如果阅读后经常要等鼠标唤醒，可延长到 5 分钟。", "Start with 1 minute. Try 5 minutes if the mouse often falls asleep while you read.")),
        Setting.Sync => new("Motion Sync",
            Pick("讓感測器讀取位置的時間和滑鼠傳送資料的時間對齊，讓游標移動的節奏更穩定。", "让传感器读取位置的时间和鼠标发送数据的时间对齐，让光标移动的节奏更稳定。", "Aligns sensor readings with the timing of reports to the computer. This can make movement feel more consistent."),
            Pick("先開啟。若覺得瞄準時反應偏慢，可關閉比較手感。", "先开启。如果瞄准时感觉反应偏慢，可关闭对比手感。", "Start with it on. Try turning it off if aiming feels less responsive.")),
        Setting.Straight => new(Tr("直線修正"),
            Pick("滑鼠接近水平或垂直移動時，會自動拉直細微的偏移。這也可能修掉你刻意做的小幅調整。", "鼠标接近水平或垂直移动时，会自动拉直细微的偏移。这也可能修掉你刻意做的小幅调整。", "Straightens nearly horizontal or vertical strokes. It can also smooth out small corrections you intended to make."),
            Pick("一般使用和瞄準時關閉。常畫直線時可以開啟。", "日常使用和瞄准时关闭。经常画直线时可以开启。", "Leave off for everyday use and aiming. Turn on for straight lines.")),
        Setting.Ripple => new(Tr("波紋抑制"),
            Pick("濾掉高 DPI 下的細微抖動。開啟後，刻意移動一小段時也可能感覺比較遲鈍。", "滤掉高 DPI 下的细微抖动。开启后，刻意移动一小段时也可能感觉比较迟钝。", "Filters tiny jitters at high DPI. This can make very small, deliberate movements feel less responsive."),
            Pick("先關閉。若慢慢移動時游標明顯抖動，再開啟試試。", "先关闭。如果缓慢移动时光标明显抖动，再开启试试。", "Leave off unless you notice jitter during slow movements.")),
        Setting.Fps => new("FPS 20K",
            Pick("讓滑鼠感測器更頻繁地讀取位置，快速移動時能記錄更多細節，也更耗電。這項設定不會提高遊戲畫面的幀率。", "让鼠标传感器更频繁地读取位置，快速移动时能记录更多细节，也更耗电。这项设置不会提高游戏画面的帧率。", "Samples mouse movement more often during fast swipes and uses more power. It does not change the game’s frame rate."),
            Pick("日常使用先關閉。常快速甩動滑鼠時可以開啟比較。", "日常使用先关闭。经常快速甩动鼠标时可以开启对比。", "Leave off for everyday use. Try it on for fast flicks.")),
        Setting.Battery => new(Tr("剩餘電量"),
            Pick("這是滑鼠回報的電量。顯示「—」時，程式暫時沒有收到有效讀值。", "这是鼠标报告的电量。显示“—”时，程序暂时没有收到有效读数。", "Shows the battery level reported by the mouse. A dash means no reading is available."),
            Pick("電量低於 20% 時可先充電，以免使用途中斷線。", "电量低于 20% 时可先充电，避免使用时断开连接。", "Consider charging below 20% to avoid interruptions.")),
        Setting.Tray => new(Tr("關閉視窗時縮到系統匣"),
            Pick("按右上角的關閉鈕後，程式會留在右下角。點一下蜻蜓圖示就能開啟快捷面板。", "点击右上角的关闭按钮后，程序会留在系统托盘。单击蜻蜓图标即可打开快捷面板。", "Closing the window keeps Studio running in the tray. Click the dragonfly icon to open quick settings."),
            Pick("常切換 DPI 就開啟。希望關閉視窗時一併結束程式就關閉。", "常切换 DPI 就开启。希望关闭窗口时同时退出程序就关闭。", "Keep on for quick access. Turn off to quit Studio when you close the window.")),
        Setting.Login => new(Tr("登入 Windows 時啟動"),
            Pick("登入這個 Windows 帳戶時，Studio 會自動在系統匣啟動，不會跳出主視窗。", "登录当前 Windows 账户时，Studio 会自动在系统托盘启动，不会弹出主窗口。", "Starts Studio in the tray when you sign in to this Windows account. The main window stays hidden."),
            Pick("每天都用 DPI 提示就開啟。偶爾才改設定可保持關閉。", "每天都用 DPI 提示就开启。偶尔才改设置可保持关闭。", "Turn on for daily DPI alerts. Leave off if you only adjust settings occasionally.")),
        Setting.Overlay => new(Tr("切換 DPI 時顯示提示"),
            Pick("Studio 偵測到 DPI 變化時，會在游標所在螢幕的上方短暫顯示數值和段位。", "Studio 检测到 DPI 变化时，会在光标所在屏幕的上方短暂显示数值和档位。", "When Studio detects a DPI change, it briefly shows the value and stage at the top of the screen containing the pointer."),
            Pick("先開啟並預覽位置。錄影或簡報時可以暫時關閉。", "先开启并预览位置。录屏或演示时可以暂时关闭。", "Turn on and preview the position. Turn off for recordings or presentations.")),
        Setting.Backup => new(Tr("滑鼠設定備份"),
            Pick("每次寫入前都會自動備份。按「立即備份」會重新讀取滑鼠設定，另存一份到這台電腦。", "每次写入前都会自动备份。点击“立即备份”会重新读取鼠标设置，在这台电脑上另存一份。", "Studio backs up settings before each write. Back up now reads the mouse again and saves a separate copy on this PC."),
            Pick("大量調整前先備份一次。Windows 版目前尚未提供還原功能。", "批量调整前先备份一次。Windows 版目前暂不提供恢复功能。", "Save a copy before changing several settings. Restore is not yet available on Windows.")),
        _ => throw new ArgumentOutOfRangeException(nameof(setting))
    };
}
