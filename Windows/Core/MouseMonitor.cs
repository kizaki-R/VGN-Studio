namespace Vgn;

// Only a validated USB or receiver session owns a writable configuration.
// The receiver remains enumerated even when the mouse is using Bluetooth.
public sealed class MouseMonitor(
    Func<bool> wiredPresent, Func<Task<BluetoothMouse?>> bluetooth, Func<int, ILink> connect) : IDisposable
{
    public MouseMonitor() : this(Hid.WiredPresent, BluetoothMouse.ConnectedAsync, pid => Hid.Connect(onlyPid: pid)) { }

    public MouseSession? Session { get; private set; }
    int pid;
    long nextCheck;
    public void Dispose()
    {
        Session?.Dispose();
        Session = null;
        nextCheck = 0;
    }

    async Task<State> Read(int target, State? last, bool full)
    {
        if (Session == null || target != pid)
        {
            Session?.Dispose();
            Session = null;
            var link = connect(target);
            if (link.Pid != target) { link.Dispose(); throw new IOException("連線已中斷"); }
            Session = new MouseSession(link);
            pid = target;
            full = true;
        }
        return full || last == null || last.Pid != pid
            ? await Session.ReadFull() : await Session.Refresh(last);
    }

    public async Task<(State? Mouse, BluetoothMouse? Bluetooth)> Poll(State? last, bool full)
    {
        // Keep fast DPI polls off the Windows device enumeration path.
        if (!full && last != null && Session != null && Environment.TickCount64 < nextCheck)
        {
            try { return (await Read(pid, last, false), null); }
            catch (Exception ex) when (ex is IOException or InvalidDataException or OperationCanceledException)
            { Dispose(); }
        }
        nextCheck = Environment.TickCount64 + 2000;
        Exception? wiredError = null;
        if (wiredPresent())
        {
            try { return (await Read(0x1005, last, full), null); }
            catch (Exception ex) when (ex is IOException or InvalidDataException or OperationCanceledException)
            { wiredError = ex; Dispose(); }
        }

        BluetoothMouse? ble;
        try { ble = await bluetooth(); }
        catch (Exception ex) when (ex is UnauthorizedAccessException or OperationCanceledException
            or System.Runtime.InteropServices.COMException or PlatformNotSupportedException)
        { ble = null; }
        if (ble != null)
        {
            Dispose();
            return (null, ble);
        }
        try { return (await Read(0x1A05, last, full), null); }
        catch
        {
            Dispose();
            if (wiredError != null) throw wiredError;
            throw;
        }
    }
}
