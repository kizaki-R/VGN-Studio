using Vgn;
if (args.Contains("--connection"))
{
    using var monitor = new MouseMonitor();
    var (usb, ble) = await monitor.Poll(null, true);
    Console.WriteLine(ble != null ? $"Bluetooth LE · {ble.Level} · read only" : usb!.Connection);
    if (ble != null && monitor.Session != null) throw new Exception("Bluetooth retained a writable session");
    return;
}
if (args.Contains("--read-only"))
{
    try
    {
        using var session = new MouseSession(Hid.Connect(Console.WriteLine));
        State s = await session.ReadForBackup();
        Console.WriteLine("Two matching profile and page reads (no backup or write)");
        Console.WriteLine($"{s.Connection} {s.Dpi} DPI {s.Hertz} Hz {s.Count} stages battery={s.Battery}%");
        s = await session.Refresh(s);
        Console.WriteLine($"Read-only refresh {s.Dpi} DPI");
    }
    catch (Exception ex)
    {
        Console.WriteLine(ex.Message);
        Environment.ExitCode = 2;
    }
    return;
}

int count = 0;
void Test(bool ok, string name)
{
    if (!ok) throw new Exception(name);
    Console.WriteLine("PASS " + name); count++;
}
async Task Reject(Func<Task> action, string label)
{
    try { await action(); }
    catch (Exception e) when (e is IOException or InvalidDataException or UnauthorizedAccessException)
    { Test(true, label); return; }
    throw new Exception(label + " was not rejected");
}
// Independent reference records for the PAW3395. No physical mouse is required.
static byte[] SyntheticPage()
{
    // Use valid synthetic pairs in unused slots. A zero-filled transfer is a fault.
    byte[] page = Enumerable.Range(0, 256).Select(i => (byte)(i % 2 == 0 ? 0 : 85)).ToArray();
    Convert.FromHexString("0154064F0451005500550154").CopyTo(page, 0);
    Convert.FromHexString("1717002727270007474700C75F5F0097777700679F9F00176767553267675532").CopyTo(page, 12);
    for (int slot = 0; slot < 8; slot++)
        Convert.FromHexString("203040C5").CopyTo(page, 44 + slot * 4);
    Convert.FromHexString("0154064F00550055").CopyTo(page, 171);
    foreach (int addr in new[] { 181, 183, 185 }) Codec.Record(0).CopyTo(page, addr);
    Convert.FromHexString("0055").CopyTo(page, 225);
    return page;
}
var fixturePath = Path.Combine(AppContext.BaseDirectory, "fixture.hex");
var fixture = File.Exists(fixturePath) ? Convert.FromHexString(File.ReadAllText(fixturePath).Trim()) : SyntheticPage();
Console.WriteLine(File.Exists(fixturePath) ? "Fixture: shared" : "Fixture: synthetic");
Test(fixture.Length == 256, "settings page length");
int[] stages = [1200, 2000, 3600, 4800, 6000, 8000, 36000, 36000];
Test(stages.Select((v, i) => Codec.Axis(fixture, i) == v && Codec.Dpi(v, v).SequenceEqual(fixture.Skip(12 + i * 4).Take(4))).All(x => x), "reference DPI records");
Test(Enumerable.Range(1, 720).Select(i => i * 50).Where(v => v <= 26050 || v % 100 == 0).All(v =>
{
    var r = Codec.Dpi(v, 1600);
    return Codec.Decode(r) == v && Codec.Decode(r, 1) == 1600;
}), "all valid DPI steps and asymmetric axes");
foreach (int n in new[] { 0, 49, 1201, 26150, 36050 }) await Reject(() => Task.FromResult(Codec.Dpi(n, n)), "DPI " + n);
Test(Codec.Rates.Select(Codec.RawHz).SequenceEqual(new[] { 8, 4, 2, 1, 16, 32, 64 }), "rate mappings");
Test(Codec.Frame(8, 0, 10).SequenceEqual(Convert.FromHexString("080000000A000000000000000000003B")), "report checksum");
Test(Codec.Check(Convert.FromHexString("03000000010100000000000000000048"), 8) == 0, "synthetic receiver checksum");
var link = new Virtual(fixture);
using var mouse = new MouseSession(link);
State s0 = await mouse.ReadFull();
Test(link.Reads == 26 && s0.Count == 6 && s0.Current == 4 && s0.Dpi == 6000 && s0.Hertz == 1000 && s0.Battery == 75, "read whole page in 26 blocks");
Test((await mouse.Refresh(s0)).Dpi == 6000, "light poll");
await Reject(() => mouse.Change(s0, 4, Codec.Record(6), _ => { }), "invalid stage");
await Reject(() => mouse.Change(s0, 2, Codec.Record(4), _ => { }), "cannot drop active stage");
await Reject(() => mouse.Change(s0, 6, Codec.Record(1), _ => { }), "unknown address");
await Reject(() => mouse.Change(s0, 4, Codec.Record(2), _ => throw new UnauthorizedAccessException()), "backup required");
link.Type = 2; link.Pid = 0x1005;
await Reject(() => mouse.Change(s0 with { Type = 2, Pid = 0x1005 }, 0, Codec.Record(64), _ => { }), "wired rate limit");
link.Type = 5; link.Pid = 0x1A05;
link.Mid = 42;
await Reject(() => mouse.ReadFull(), "unknown model");
link.Mid = 43; link.Online = false;
await Reject(() => mouse.Change(s0, 4, Codec.Record(2), _ => { }), "asleep");
link.Online = true; link.BadCrc = true;
await Reject(() => mouse.ReadFull(), "bad reply checksum");
link.BadCrc = false; link.BadLength = true;
await Reject(() => mouse.ReadFull(), "short EEPROM reply");
link.BadLength = false; link.Page[10] ^= 1;
await Reject(() => mouse.Change(s0, 4, Codec.Record(1), _ => { }), "stale page");
link.Page[10] ^= 1;
Test(link.Writes == 0, "all rejected actions left page untouched");
State current = s0;
foreach (var (addr, value) in new (int, byte[])[]{
    (4,Codec.Record(2)),(0,Codec.Record(16)),(20,Codec.Dpi(1600,3200)),(52,Codec.Record(0,168,255)),
    (10,Codec.Record(2)),(2,Codec.Record(8)),(171,Codec.Record(0)),(173,Codec.Record(90)),
    (175,Codec.Record(1)),(177,Codec.Record(1)),(225,Codec.Record(1))})
{
    var original = link.Page.ToArray();
    bool saved = false;
    current = await mouse.Change(current, addr, value, old => saved = old.Page.SequenceEqual(original));
    Test(saved && current.Page.SequenceEqual(link.Page) && value.SequenceEqual(link.Page.Skip(addr).Take(value.Length)), "backup/write/readback " + addr);
}
link.IgnoreWrite = true;
await Reject(() => mouse.Change(current, 4, Codec.Record(5), _ => { }), "readback mismatch");

var receiver = new Virtual(fixture);
using var check = new MouseSession(receiver);
receiver.Echo = true;
try { await check.ReadFull(); throw new Exception("accepted echo"); }
catch (InvalidDataException) { Test(receiver.Reads == 0, "echo is not sleep"); }
receiver.Echo = false;
receiver.Status = 2;
try { await check.Refresh(s0); throw new Exception("accepted unknown status"); }
catch (InvalidDataException) { Test(true, "invalid status is not sleep"); }
receiver.Status = 1;
receiver.Drop = 210;
receiver.Partial = true;
var recovered = await check.ReadFull();
Test(recovered.Page.SequenceEqual(fixture) && receiver.Reads == 28, "recover zero and partially dropped blocks");
receiver.Drop = 250;
Test((await check.ReadFull()).Page.SequenceEqual(fixture), "recover short final block");
receiver.Persistent = true;
receiver.Drop = 210;
await Reject(() => check.ReadFull(), "persistent zero block stops the full read");
receiver.Drop = 180;
await Reject(() => check.ReadFull(), "persistent invalid sensor records");
receiver.Persistent = false;
receiver.Drop = -1;
receiver.Timeout = 80;
int beforeReads = receiver.Reads;
Test((await check.ReadFull()).Page.SequenceEqual(fixture) && receiver.Reads == beforeReads + 27, "retry only the timed out block");
receiver.Timeout = 0;
Test((await check.Refresh(s0)).Current == s0.Current, "recover light poll timeout");
receiver.Persistent = true;
receiver.Timeout = 0;
beforeReads = receiver.Reads;
try { await check.ReadFull(); throw new Exception("accepted timeout"); }
catch (OperationCanceledException) { Test(receiver.Reads == beforeReads + 2, "bounded timeout retries"); }
receiver.Persistent = false;
receiver.Timeout = -1;
receiver.ChangeAt = receiver.Reads + 26 + 22;
bool recorded = false;
await Reject(() => check.Change(s0, 4, Codec.Record(1), _ => recorded = true), "two fresh snapshots disagree");
Test(!recorded && receiver.Writes == 0, "bad snapshots neither saved nor written");
receiver.LostAck = true;
try { await check.Change(s0, 4, Codec.Record(1), _ => recorded = true); throw new Exception("accepted missing acknowledgement"); }
catch (OperationCanceledException) { Test(recorded && receiver.Writes == 1, "lost acknowledgement does not replay write"); }
var unit = new Virtual(fixture);
using var profileCheck = new MouseSession(unit);
unit.Tail = 10;
Test((await profileCheck.ReadFull()).Page.SequenceEqual(fixture), "ten-byte tail cropped to 256");
foreach (byte length in new byte[] { 5, 7, 8, 9, 11 })
{
    unit.Tail = length;
    await Reject(() => profileCheck.ReadFull(), $"reject tail length {length}");
}
unit.Tail = 6;
unit.BatterySize = 1;
Test((await profileCheck.ReadFull()).Battery == null, "short battery response");
unit.BatterySize = 2; unit.Charging = 2;
Test((await profileCheck.ReadFull()).Battery == null, "invalid charging flag");
unit.Charging = 0;
unit.Type = 2;
await Reject(() => profileCheck.ReadFull(), "receiver with wired identity");
unit.Pid = 0x1005; unit.Type = 5;
await Reject(() => profileCheck.ReadFull(), "wired device with receiver identity");
unit.Type = 2;
beforeReads = unit.Reads;
var wired = await profileCheck.ReadForBackup();
Test(unit.Reads == beforeReads + 52 && wired.Profile == 0, "wired double read");
foreach (var expected in new[] { wired, s0 })
{
    unit.Pid = expected.Pid; unit.Type = (byte)expected.Type;
    unit.HasProfile = false;
    await Reject(() => profileCheck.ReadForBackup(), $"reject missing profile {unit.Pid:X}");
    unit.HasProfile = true;
    unit.ChangeProfile = true;
    await Reject(() => profileCheck.Change(expected, 4, Codec.Record(1), _ => throw new Exception("saved stale profile")), $"reject profile switch {unit.Pid:X}");
    unit.ChangeProfile = false;
    await Reject(() => profileCheck.Change(expected with { Profile = 1 }, 4, Codec.Record(1), _ => throw new Exception("saved stale profile")), $"reject stale profile {unit.Pid:X}");
}
Test(unit.Writes == 0, "failed identity and profile checks never write");
const string blePath = @"HID#{00001812-0000-1000-8000-00805f9b34fb}_Dev_VID&023554_PID&F533_REV&0100";
Test(BluetoothMouse.Matches(blePath.ToLowerInvariant()), "Bluetooth Master interface");
Test(!BluetoothMouse.Matches(blePath.Replace("F533", "F534")), "ignore other Bluetooth mouse");
Test(new BluetoothMouse(blePath, 101).Level == "—" && new BluetoothMouse(blePath, 0).Level == "0%", "battery boundaries");
var dongle = new Virtual(fixture) { Online = false };
var cable = new Virtual(fixture) { Pid = 0x1005, Type = 2 };
bool plugged = false;
BluetoothMouse? radio = new(blePath, 80);
using var monitorTest = new MouseMonitor(() => plugged, () => Task.FromResult<BluetoothMouse?>(radio),
    pid => pid == 0x1005 ? cable : dongle);
var currentLink = await monitorTest.Poll(null, true);
Test(currentLink.Bluetooth?.Battery == 80 && monitorTest.Session == null && dongle.Reads == 0, "BLE with sleeping receiver attached");
radio = null; dongle.Online = true;
currentLink = await monitorTest.Poll(null, false);
Test(currentLink.Mouse?.Pid == 0x1A05 && currentLink.Bluetooth == null, "BLE to receiver");
radio = new(blePath, null); dongle.Online = false;
currentLink = await monitorTest.Poll(currentLink.Mouse, false);
Test(currentLink.Bluetooth?.Level == "—" && currentLink.Mouse == null && monitorTest.Session == null, "recheck BLE on receiver sleep, no stale battery");
plugged = true;
currentLink = await monitorTest.Poll(null, false);
Test(currentLink.Mouse?.Pid == 0x1005 && currentLink.Bluetooth == null, "verified USB takes priority");
cable.Online = false;
currentLink = await monitorTest.Poll(currentLink.Mouse, false);
Test(currentLink.Bluetooth != null && monitorTest.Session == null, "inactive cable falls back to BLE");
radio = null; plugged = false;
await Reject(() => monitorTest.Poll(null, true), "BLE disconnected and receiver asleep");
Test(monitorTest.Session == null && dongle.Writes + cable.Writes == 0, "device discovery never writes");
Console.WriteLine($"{count} passed");

sealed class Virtual(byte[] data) : ILink
{
    public int Pid { get; set; } = 0x1A05;
    public byte Tail = 6, BatterySize = 2, Charging;
    public bool HasProfile = true, ChangeProfile;
    byte profile;
    public int Reads, Writes;
    public byte Mid = 43, Type = 5;
    public bool Online = true, BadCrc, BadLength, IgnoreWrite;
    public byte Status = 1;
    public int Timeout = -1, Drop = -1, ChangeAt = -1;
    public bool Persistent, Echo, Partial, LostAck;
    public byte[] Page = data.ToArray();
    public void Dispose() { }
    public Task<byte[]> Exchange(byte[] q)
    {
        if (q.Length != 16 || Codec.Check(q, 8) != 0) throw new Exception("invalid host frame");
        byte[] a = new byte[16];
        a[0] = q[0];
        switch (q[0])
        {
            case 1: a[9] = 118; a[10] = Mid; a[11] = Type; break;
            case 3:
                if (Echo) return Task.FromResult(q);
                a[4] = 1; a[5] = Online ? Status : (byte)0; break;
            case 4: a[4] = BatterySize; a[5] = 75; a[6] = Charging; break;
            case 14:
                a[4] = HasProfile ? (byte)1 : (byte)0;
                a[5] = ChangeProfile ? ++profile : (byte)0;
                break;
            case 8:
                Reads++; a[3] = q[3]; a[4] = BadLength ? (byte)0 : q[4];
                if (q[3] == 250 && q[4] == 6) a[4] = Tail;
                if (q[3] == Timeout)
                {
                    if (!Persistent) Timeout = -1;
                    throw new OperationCanceledException();
                }
                Array.Copy(Page, q[3], a, 5, q[4]);
                if (q[3] == Drop)
                {
                    Array.Clear(a, 5, q[4]);
                    if (!Persistent) Drop = -1;
                }
                if (Partial && q[3] == 180) { Array.Clear(a, 6, 9); Partial = false; }
                if (Reads == ChangeAt) a[8] ^= 1;
                break;
            case 7:
                Writes++;
                if (!IgnoreWrite) Array.Copy(q, 5, Page, q[3], q[4]);
                if (LostAck) throw new OperationCanceledException();
                break;
            default: throw new Exception("unexpected request");
        }
        a[15] = Codec.Check(a, 8);
        if (BadCrc) a[15]++;
        return Task.FromResult(a);
    }
}
