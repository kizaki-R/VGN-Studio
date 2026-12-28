#if DEBUG
using System.Windows.Media.Imaging;
using System.Windows.Automation;

namespace Studio;

public partial class App
{
    async Task Smoke(string path)
    {
        void Check(bool pass, string test)
        {
            if (!pass) throw new InvalidOperationException(test);
            File.AppendAllText(path, "PASS " + test + Environment.NewLine);
        }
        try
        {
            Prefs.ToTray = true; Prefs.Hud = true;
            Check(tray?.Visible == true, "notification icon and menu created");
            Open();
            await Task.Delay(200);
            Check(DashboardWindow.IsVisible, "main window");
            DashboardWindow.Close();
            Check(!DashboardWindow.IsVisible, "close to tray");
            TryDemo();
            Quick.Toggle();
            await Task.Delay(120);
            Check(Quick.IsVisible, "quick controls");
            await Set(4, 3);
            Check(Data?.Dpi == 2400 && hud.IsVisible, "DPI and HUD");
            Open();
            Check(!Quick.IsVisible && DashboardWindow.IsVisible, "return from tray");
            await Task.Delay(2200);
            Check(!hud.IsVisible, "HUD timeout");
            DashboardWindow.Navigate(2);
            await Set(171, 0);
            Check(Data!.Page[171] == 0, "performance changes");
            await Rescan();
            Check(!Demo, "back to real link");
        }
        catch (Exception ex) { File.AppendAllText(path, "FAIL " + ex); }
        finally { Quit(); }
    }
    void Snapshots(string folder)
    {
        Directory.CreateDirectory(folder);
        DashboardWindow = new Shell(this); Quick = new Quick(this);
        void SaveView(FrameworkElement view, string name, int width, int height, double scale = 1)
        {
            view.Measure(new Size(width, height));
            var size = new Size(width, height == 2000 ? view.DesiredSize.Height : height);
            view.Arrange(new Rect(size)); view.UpdateLayout();
            var bmp = new RenderTargetBitmap((int)(width * scale), (int)Math.Ceiling(size.Height * scale), 96 * scale, 96 * scale, PixelFormats.Pbgra32);
            bmp.Render(view);
            var enc = new PngBitmapEncoder();
            enc.Frames.Add(BitmapFrame.Create(bmp));
            using var f = File.Create(Path.Combine(folder, name + ".png")); enc.Save(f);
        }
        var main = (FrameworkElement)DashboardWindow.Content;
        static int HintCount(DependencyObject parent)
        {
            if (parent is HelpButton button)
            {
                if (string.IsNullOrWhiteSpace(AutomationProperties.GetHelpText(button)))
                    throw new InvalidDataException("Missing accessible help");
                return 1;
            }
            int count = 0;
            for (int i = 0; i < VisualTreeHelper.GetChildrenCount(parent); i++)
                count += HintCount(VisualTreeHelper.GetChild(parent, i));
            return count;
        }
        Update(null, "滑鼠休眠中，移動滑鼠即可喚醒", true);
        SaveView(main, "sleep", 988, 708);
        Update(null, "藍牙已連線", true, new BluetoothMouse("sample", 80));
        DashboardWindow.Navigate(2);
        SaveView(main, "bluetooth", 988, 708);
        SaveView((FrameworkElement)Quick.Content, "bluetooth-tray", 366, 2000);
        if (Data != null || Bluetooth?.Battery != 80 || HintCount(main) != 2 || HintCount(Quick.Body) != 2)
            throw new InvalidDataException("Bluetooth must show only read-only controls");
        Update(null, "藍牙已連線", true, new BluetoothMouse("sample", null));
        SaveView(main, "bluetooth-compact", 830, 570, 1.5);
        Demo = true; Update(Sample(), Pick("範例資料", "示例数据", "Sample data"), true);
        if (Bluetooth != null || Data == null) throw new InvalidDataException("Bluetooth state was not cleared");
        SaveView(main, "dashboard", 988, 708);
        SaveView(main, "overview", 988, 708, 2);
        SaveView((FrameworkElement)Quick.Content, "tray", 366, 2000);
        if (HintCount(main) != 7 || HintCount(Quick.Body) != 5)
            throw new InvalidDataException("Missing dashboard or tray hints");
        SaveView(main, "compact", 830, 570, 1.5);
        for (int i = 1; i < 4; i++)
        {
            DashboardWindow.Navigate(i); DashboardWindow.Body.BeginAnimation(UIElement.OpacityProperty, null);
            SaveView(main, "tab" + i, 988, 708);
            int expected = i switch { 1 => 2 + Data!.Count, 2 => 8, _ => 5 };
            if (HintCount(main) != expected) throw new InvalidDataException($"Missing help on tab {i}");
            SaveView(main, "compact" + i, 830, 570, 1.5);
        }
        foreach (var setting in Enum.GetValues<Setting>())
        {
            var card = new HelpButton(setting).Card();
            SaveView(card, "help-" + setting, 310, 2000, 1.5);
            if (card.DesiredSize.Height > 300) throw new InvalidDataException($"Oversized help: {setting}");
        }
    }
}
#endif
