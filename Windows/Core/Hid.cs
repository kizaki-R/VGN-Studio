using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;

namespace Vgn;

public interface ILink : IDisposable
{
    int Pid { get; }
    Task<byte[]> Exchange(byte[] frame);
}

public sealed class Hid : ILink
{
    // Windows exposes each top-level collection separately. Report 8 lives
    // on FF02:02, not on the mouse, keyboard, or 48-byte vendor collection.
    [DllImport("hid.dll")] static extern void HidD_GetHidGuid(out Guid guid);
    [DllImport("cfgmgr32.dll", CharSet = CharSet.Unicode, ExactSpelling = true)] static extern int CM_Get_Device_Interface_List_SizeW(out uint size, ref Guid id, IntPtr device, uint flags);
    [DllImport("cfgmgr32.dll", CharSet = CharSet.Unicode, ExactSpelling = true)] static extern int CM_Get_Device_Interface_ListW(ref Guid id, IntPtr device, [Out] char[] list, uint size, uint flags);
    [DllImport("hid.dll")] static extern bool HidD_GetPreparsedData(SafeFileHandle file, out IntPtr ptr);
    [DllImport("hid.dll")] static extern bool HidD_FreePreparsedData(IntPtr ptr);
    [DllImport("hid.dll")] static extern int HidP_GetCaps(IntPtr ptr, [Out] ushort[] caps);
    [DllImport("hid.dll")] static extern bool HidD_FlushQueue(SafeFileHandle file);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, ExactSpelling = true, SetLastError = true)]
    static extern SafeFileHandle CreateFileW(string name, uint access, int share, IntPtr attr, int mode, uint flags, IntPtr template);

    readonly FileStream stream;
    readonly int input, output;
    public int Pid { get; }

    Hid(SafeFileHandle handle, int pid, ushort[] caps)
    {
        Pid = pid;
        input = caps[2];
        output = caps[3];
        stream = new FileStream(handle, FileAccess.ReadWrite, 1, true);
    }

    static string[] Interfaces()
    {
        HidD_GetHidGuid(out var guid);
        if (CM_Get_Device_Interface_List_SizeW(out uint size, ref guid, 0, 0) != 0)
            throw new IOException("無法列舉 HID 裝置");
        char[] list = new char[size];
        if (CM_Get_Device_Interface_ListW(ref guid, 0, list, size, 0) != 0)
            throw new IOException("裝置清單已變更，正在重試");
        return new string(list).Split('\0', StringSplitOptions.RemoveEmptyEntries);
    }

    public static bool WiredPresent() => Interfaces().Any(p =>
        p.StartsWith(@"\\?\HID#VID_391D&PID_1005", StringComparison.OrdinalIgnoreCase));

    public static Hid Connect(Action<string>? trace = null, int? onlyPid = null)
    {
        bool denied = false;
        foreach (string path in Interfaces().OrderByDescending(p => p.Contains("&PID_1005", StringComparison.OrdinalIgnoreCase)))
        {
            string id = path.ToUpperInvariant();
            if (!id.StartsWith(@"\\?\HID#VID_391D&PID_")) continue;
            int pid = id.Contains("&PID_1A05") ? 0x1A05 : id.Contains("&PID_1005") ? 0x1005 : 0;
            if (pid == 0 || (onlyPid.HasValue && pid != onlyPid.Value)) continue;
            using var info = CreateFileW(path, 0, 3, 0, 3, 0, 0);
            if (info.IsInvalid || !HidD_GetPreparsedData(info, out var ptr)) continue;
            ushort[] caps = new ushort[32];
            try { if (HidP_GetCaps(ptr, caps) != 0x110000) continue; }
            finally { HidD_FreePreparsedData(ptr); }
            trace?.Invoke($"{pid:X4} usage {caps[1]:X4}:{caps[0]:X4} IN {caps[2]} OUT {caps[3]}");
            if (caps[1] != 0xFF02 || caps[0] != 2 || caps[2] != 17 || caps[3] != 17) continue;
            var handle = CreateFileW(path, 0xc0000000, 3, 0, 3, 0x40000000, 0);
            if (handle.IsInvalid) { handle.Dispose(); denied = true; continue; }
            return new Hid(handle, pid, caps);
        }
        throw new IOException(denied ? "裝置忙碌，請先關閉其他滑鼠設定程式" : "等待 USB 接收器或有線滑鼠");
    }

    public async Task<byte[]> Exchange(byte[] frame)
    {
        using var timeout = new CancellationTokenSource(1250);
        byte[] request = new byte[output], reply = new byte[input];
        request[0] = 8;
        frame.CopyTo(request, 1);
        HidD_FlushQueue(stream.SafeFileHandle);
        await stream.WriteAsync(request, timeout.Token);
        while (true)
        {
            int n = await stream.ReadAsync(reply, timeout.Token);
            if (n == 0) throw new IOException("已中斷連線");
            if (n < 17 || reply[0] != 8 || reply[1] != frame[0]) continue;
            if (frame[0] == 8 && (reply[3] != frame[2] || reply[4] != frame[3])) continue;
            return reply[1..17];
        }
    }

    public void Dispose() => stream.Dispose();
}
