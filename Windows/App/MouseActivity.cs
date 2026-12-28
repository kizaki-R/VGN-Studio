using System.Runtime.InteropServices;
using System.Text;
using System.Windows.Interop;

namespace Studio;

// Foreground-only mouse reports, registered exclusively during the user's test.
// Resolve the exact BLE mouse handle before subscribing. Keep only counts.
internal sealed class MouseActivity : IDisposable
{
    [StructLayout(LayoutKind.Sequential)]
    struct Source { public IntPtr Device; public uint Type; }
    [StructLayout(LayoutKind.Sequential)]
    struct Registration { public ushort Page, Usage; public uint Flags; public IntPtr Target; }
    [StructLayout(LayoutKind.Sequential)]
    struct Header { public uint Type, Size; public IntPtr Device, Param; }
    [StructLayout(LayoutKind.Explicit, Size = 24)]
    struct Mouse
    {
        [FieldOffset(4)] public ushort Buttons;
        [FieldOffset(12)] public int X;
        [FieldOffset(16)] public int Y;
    }
    [StructLayout(LayoutKind.Sequential)]
    struct Report { public Header Header; public Mouse Mouse; }
    [DllImport("user32.dll")] static extern uint GetRawInputDeviceList([Out] Source[]? items, ref uint count, uint size);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    static extern uint GetRawInputDeviceInfoW(IntPtr device, uint command, StringBuilder? name, ref uint size);
    [DllImport("user32.dll")] static extern bool RegisterRawInputDevices([In] Registration[] items, uint count, uint size);
    [DllImport("user32.dll")] static extern uint GetRawInputData(IntPtr handle, uint command, out Report data, ref uint size, uint headerSize);

    public static IntPtr FindMouse(string path)
    {
        uint count = 0, size = (uint)Marshal.SizeOf<Source>();
        if (GetRawInputDeviceList(null, ref count, size) != 0 || count == 0) return IntPtr.Zero;
        var items = new Source[count];
        uint found = GetRawInputDeviceList(items, ref count, size);
        if (found > items.Length) return IntPtr.Zero;
        foreach (var item in items.Take((int)found))
        {
            if (item.Type != 0 || item.Device == IntPtr.Zero) continue;
            uint chars = 0;
            if (GetRawInputDeviceInfoW(item.Device, 0x20000007, null, ref chars) != 0 || chars == 0) continue;
            var name = new StringBuilder((int)chars);
            if (GetRawInputDeviceInfoW(item.Device, 0x20000007, name, ref chars) != uint.MaxValue &&
                string.Equals(path, name.ToString(), StringComparison.OrdinalIgnoreCase)) return item.Device;
        }
        return IntPtr.Zero;
    }

    HwndSource? source;
    IntPtr device;
    long deadline;
    public int Moves { get; private set; }
    public int Actions { get; private set; }
    public bool Running => source != null;
    public int Seconds => (int)Math.Max(0, (deadline - Environment.TickCount64 + 999) / 1000);

    public bool Start(Window owner, string path)
    {
        if (Running || !owner.IsActive || PresentationSource.FromVisual(owner) is not HwndSource target) return false;
        device = FindMouse(path);
        if (device == IntPtr.Zero || !RegisterRawInputDevices(
            [new Registration { Page = 1, Usage = 2, Target = target.Handle }], 1, (uint)Marshal.SizeOf<Registration>())) return false;
        Moves = Actions = 0;
        deadline = Environment.TickCount64 + 60000;
        source = target;
        source.AddHook(OnInput);
        return true;
    }

    IntPtr OnInput(IntPtr hwnd, int message, IntPtr param, IntPtr handle, ref bool handled)
    {
        if (message != 0xFF || param != IntPtr.Zero || !Running || Seconds == 0) return IntPtr.Zero;
        uint size = (uint)Marshal.SizeOf<Report>();
        if (GetRawInputData(handle, 0x10000003, out var report, ref size, (uint)Marshal.SizeOf<Header>()) !=
            Marshal.SizeOf<Report>() || report.Header.Type != 0 || report.Header.Device != device) return IntPtr.Zero;
        if (report.Mouse.Buttons != 0) Actions++;
        if (report.Mouse.X != 0 || report.Mouse.Y != 0) Moves++;
        return IntPtr.Zero;
    }

    public void Dispose()
    {
        if (source == null) return;
        source.RemoveHook(OnInput);
        RegisterRawInputDevices([new Registration { Page = 1, Usage = 2, Flags = 1 }], 1, (uint)Marshal.SizeOf<Registration>());
        source = null;
        device = IntPtr.Zero;
    }
}
