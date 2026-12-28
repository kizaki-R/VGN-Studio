using Windows.Devices.Bluetooth;
using Windows.Devices.Enumeration;

namespace Vgn;

// Bluetooth never implements ILink. It can supply status and an input source,
// but has no path to configuration packets, backups or firmware.
public sealed class BluetoothMouse(string mousePath, int? battery)
{
    public string MousePath { get; } = mousePath;
    public int? Battery { get; } = battery is >= 0 and <= 100 ? battery : null;
    public string Level => Battery is int n ? $"{n}%" : "—";

    const string Connected = "System.Devices.Aep.IsConnected";
    const string Container = "System.Devices.Aep.ContainerId";
    const string BatteryKey = "{104EA319-6EE2-4701-BD47-8DDBF425BBE5} 2";
    const string MouseClass = "{378DE44C-56EF-11D1-BC8C-00A0C91405DD}";
    public static bool Matches(string path) =>
        path.Contains("{00001812-0000-1000-8000-00805f9b34fb}", StringComparison.OrdinalIgnoreCase)
        && path.Contains("VID&023554_PID&F533_", StringComparison.OrdinalIgnoreCase);

    public static async Task<BluetoothMouse?> ConnectedAsync()
    {
        using var timeout = new CancellationTokenSource(TimeSpan.FromSeconds(3));
        var query = BluetoothLEDevice.GetDeviceSelectorFromConnectionStatus(BluetoothConnectionStatus.Connected);
        var endpoints = await DeviceInformation.FindAllAsync(query, new[] { Connected, Container })
            .AsTask(timeout.Token).ConfigureAwait(false);
        BluetoothMouse? result = null;
        foreach (var endpoint in endpoints)
        {
            if (!string.Equals(endpoint.Name, "Dragonfly 3 Master", StringComparison.OrdinalIgnoreCase) ||
                !endpoint.Properties.TryGetValue(Connected, out var connected) || connected is not true ||
                !endpoint.Properties.TryGetValue(Container, out var value) || value is not Guid id || id == Guid.Empty)
                continue;
            string filter = $"System.Devices.ContainerId:={id:B}";
            var mice = await DeviceInformation.FindAllAsync(
                filter + " AND System.Devices.InterfaceClassGuid:=" + MouseClass,
                Array.Empty<string>(), DeviceInformationKind.DeviceInterface).AsTask(timeout.Token).ConfigureAwait(false);
            var matches = mice.Where(m => m.IsEnabled && Matches(m.Id)).ToArray();
            if (matches.Length == 0) continue;
            if (matches.Length != 1 || result != null) return null;
            // Battery is an optional PnP property of the parent LE node. Never
            // substitute the receiver or a cached value from another device.
            int? percent = null;
            try
            {
                var nodes = await DeviceInformation.FindAllAsync(filter, new[] { BatteryKey }, DeviceInformationKind.Device)
                    .AsTask(timeout.Token).ConfigureAwait(false);
                var levels = nodes.Where(n => n.Id.StartsWith(@"BTHLE\DEV_", StringComparison.OrdinalIgnoreCase)
                    && n.Properties.TryGetValue(BatteryKey, out var level) && level is byte)
                    .Select(n => (byte)n.Properties[BatteryKey]).ToArray();
                if (levels.Length == 1) percent = levels[0];
            }
            catch (Exception ex) when (ex is UnauthorizedAccessException or OperationCanceledException or System.Runtime.InteropServices.COMException) { }
            result = new BluetoothMouse(matches[0].Id, percent);
        }
        return result;
    }
}
