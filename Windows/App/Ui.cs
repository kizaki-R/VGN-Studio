global using static Studio.Ui;
global using static Studio.Locale;
using System.Windows.Automation;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Shapes;
using System.Windows.Media.Animation;

namespace Studio;

static class Ui
{
    public const string Muted = "#A3B1CC", Text = "#F2F6FF", Accent = "#9BADFF", Glow = "#66E0E4", PanelBg = "#161D2C", Line = "#28334A";
    public static Brush Ink(string color) => (Brush)new BrushConverter().ConvertFromString(color)!;
    public static LinearGradientBrush Gradient(string a, string b) => new((Color)ColorConverter.ConvertFromString(a), (Color)ColorConverter.ConvertFromString(b), 20);
    public static TextBlock T(string s, double size = 14, string color = Text, bool bold = false) => new()
    { Text = s, FontSize = size, Foreground = Ink(color), FontWeight = bold ? FontWeights.SemiBold : FontWeights.Normal, VerticalAlignment = VerticalAlignment.Center };
    public static TextBlock Icon(string s, double size = 16, string color = Text)
    {
        var t = T(s, size, color); t.FontFamily = new FontFamily("Segoe Fluent Icons, Segoe MDL2 Assets"); return t;
    }
    public static StackPanel Stack(params UIElement[] items)
    {
        var s = new StackPanel(); foreach (var item in items) s.Children.Add(item); return s;
    }
    public static StackPanel Row(params UIElement[] items)
    {
        var s = Stack(items); s.Orientation = Orientation.Horizontal; s.VerticalAlignment = VerticalAlignment.Center; return s;
    }
    public static TElement Space<TElement>(this TElement item, double left = 0, double top = 0, double right = 0, double bottom = 0) where TElement : FrameworkElement
    { item.Margin = new Thickness(left, top, right, bottom); return item; }
    public static Grid Pair(UIElement left, UIElement right)
    {
        Grid g = new(); g.ColumnDefinitions.Add(new()); g.ColumnDefinitions.Add(new() { Width = GridLength.Auto });
        Grid.SetColumn(right, 1); g.Children.Add(left); g.Children.Add(right); return g;
    }
    public static Border Box(UIElement content, double pad = 18, double radius = 15, string color = PanelBg, string line = Line) =>
        new() { Child = content, CornerRadius = new CornerRadius(radius), Background = Ink(color), BorderBrush = Ink(line), BorderThickness = new Thickness(1), Padding = new Thickness(pad) };
    public static Button Btn(string title, Action run, bool primary = false, string? symbol = null)
    {
        var b = new Button { Content = symbol == null ? title : Row(Icon(symbol, 15).Space(right: 8), T(title, 13, Text, true)), HorizontalContentAlignment = HorizontalAlignment.Center };
        if (primary) { b.Background = Gradient("#486BDD", "#7054D4"); b.BorderBrush = Ink("#778AFB"); b.FontWeight = FontWeights.SemiBold; }
        AutomationProperties.SetName(b, title);
        b.Click += (_, _) => run();
        return b;
    }
    public static Button Glyph(string icon, string title, Action action)
    {
        var b = Btn(title, action); b.Content = Icon(icon, 15, Muted); b.ToolTip = title; b.Padding = new Thickness(11, 8, 11, 8);
        b.Background = b.BorderBrush = Brushes.Transparent; return b;
    }
    public static UniformGrid Choices(int[] values, int selected, Action<int> select, Func<int, string>? label = null)
    {
        UniformGrid g = new() { Rows = 1 };
        foreach (int v in values)
        {
            var b = Btn(label?.Invoke(v) ?? v.ToString(), () => select(v), v == selected).Space(2, 0, 2);
            b.Padding = new Thickness(3, 8, 3, 8); b.FontSize = 13; g.Children.Add(b);
        }
        return g;
    }
    public static UniformGrid Stages(App app, bool small = false)
    {
        var s = app.Data!;
        UniformGrid g = new() { Columns = small ? Math.Min(4, s.Count) : s.Count };
        for (int i = 0; i < s.Count; i++)
        {
            int index = i;
            string dpi = Codec.Axis(s.Page, i).ToString("N0");
            bool selected = s.Current == index;
            var b = Btn(dpi, async () => { if (!selected) await app.Set(4, index); }).Space(3, 3, 3, 3);
            b.ToolTip = Pick($"切換至第 {i + 1} 段", $"切换至第 {i + 1} 档", $"Switch to stage {i + 1}") + $" · {dpi} DPI";
            AutomationProperties.SetName(b, (string)b.ToolTip);
            b.Content = Row(new Ellipse { Fill = Ink(s.Color(i)), Height = 7, Width = 7 }.Space(right: 6), T(dpi, small ? 12 : 13, Text, true));
            b.Padding = new Thickness(1, small ? 8 : 11, 1, small ? 8 : 11);
            if (selected) { b.Background = Ink("#2B3763"); b.BorderBrush = Ink("#8299FF"); }
            g.Children.Add(b);
        }
        return g;
    }
    public static StackPanel WithHelp(TextBlock label, Setting setting) =>
        Row(label, new HelpButton(setting).Space(left: 3));

    public static Grid Toggle(Setting setting, string title, string hint, bool on, Action<bool> action)
    {
        var c = new CheckBox { IsChecked = on, VerticalAlignment = VerticalAlignment.Center };
        c.Click += (_, _) => action(c.IsChecked == true);
        AutomationProperties.SetName(c, title);
        var s = Stack(WithHelp(T(title, 14, Text, true), setting));
        if (hint != "")
        {
            var sub = T(hint, 12, Muted).Space(top: 4, right: 7);
            sub.TextWrapping = TextWrapping.Wrap;
            s.Children.Add(sub);
        }
        return Pair(s, c);
    }
    public static StackPanel LanguageBar(App app)
    {
        var group = Row();
        AutomationProperties.SetName(group, Tr("語言"));
        for (int i = 0; i < Codes.Length; i++)
        {
            var code = Codes[i];
            var item = Btn(Labels[i], () => app.ChangeLanguage(code), code == Code).Space(2, 0, 2);
            item.FontSize = 12;
            item.Width = 45;
            item.Padding = new Thickness(3, 5, 3, 5);
            item.ToolTip = Names[i];
            AutomationProperties.SetName(item, Names[i]);
            group.Children.Add(item);
        }
        group.Children.Add(new HelpButton(Setting.Language).Space(left: 2));
        return group;
    }

    public static string Hz(int hz) => hz >= 1000 ? $"{hz / 1000}K" : hz.ToString();
    public static void Reveal(UIElement item) => item.BeginAnimation(UIElement.OpacityProperty, new DoubleAnimation(.35, 1, TimeSpan.FromMilliseconds(160)));
}
