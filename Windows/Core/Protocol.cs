namespace Vgn;

public static class Codec
{
    public static readonly int[] Rates = [125, 250, 500, 1000, 2000, 4000, 8000];
    public static readonly int[] Sleep = [1, 3, 6, 12, 30, 60, 90];
    public static int MaxHz(int type) => type switch { 1 => 4000, 3 or 5 => 8000, 4 => 2000, _ => 1000 };
    public static int RawHz(int hz) => hz <= 1000 ? 1000 / hz : hz / 2000 * 16;
    public static byte Check(IEnumerable<byte> data, int id = 0) => (byte)(85 - id - data.Sum(x => (int)x));
    public static byte[] Record(params byte[] data) => [.. data, Check(data)];
    public static bool Valid(byte[] data) => data.Length >= 2 && Check(data) == 0;
    public static byte[] Dpi(int x, int y)
    {
        static (int raw, int flag) Axis(int v)
        {
            int step = v >= 26100 ? 100 : 50;
            if (v < 50 || v > 36000 || v % step != 0)
                throw new InvalidDataException("DPI 範圍為 50–36,000。26,100 起每次增加 100，其餘每次增加 50。");
            return (v / step - 1, step == 100 ? 1 : 0);
        }
        var a = Axis(x); var b = Axis(y);
        return Record((byte)a.raw, (byte)b.raw, (byte)((a.raw >> 8 << 2) | (b.raw >> 8 << 6) | a.flag | (b.flag << 4)));
    }
    public static int Axis(byte[] page, int stage, int axis = 0)
    {
        return Decode(page.AsSpan(12 + 4 * stage, 4), axis);
    }
    public static int Decode(ReadOnlySpan<byte> page, int axis = 0)
    {
        int p = 0, flags = page[2] >> (4 * axis);
        int val = page[p + axis] + ((flags >> 2 & 3) << 8);
        return (val + 1) * 50 << ((flags & 1) + (flags >> 1 & 1));
    }
    public static byte[] Frame(byte op, int addr = 0, int length = 0, params byte[] payload)
    {
        if (length > 10 || payload.Length > 10 || addr < 0 || addr > 255) throw new InvalidDataException();
        byte[] frame = new byte[16];
        frame[0] = op; frame[3] = (byte)addr; frame[4] = (byte)length;
        payload.CopyTo(frame, 5); frame[15] = Check(frame, 8);
        return frame;
    }
}

public record State(int Pid, int Type, byte[] Page, int? Battery, bool Charging, byte? Profile = null)
{
    public int Count => Page[2];
    public int Current => Page[4];
    public int Hertz => Codec.Rates.FirstOrDefault(x => Codec.RawHz(x) == Page[0]);
    public int Dpi => Codec.Axis(Page, Current);
    public int MaxHz => Codec.MaxHz(Type);
    public string Connection => Type is 2 or 3 ? "USB 有線" : "2.4 GHz 無線";
    public string Color(int i) => "#" + Convert.ToHexString(Page, 44 + 4 * i, 3);
    internal static bool SuspectBlock(byte[] page, int start)
    {
        // A receiver can return a valid packet checksum around an empty payload.
        if (page.AsSpan(start, Math.Min(10, 256 - start)).IndexOfAnyExcept((byte)0) < 0) return true;
        if (start != 180) return false;
        // Some transfers preserve byte 180 but lose the following sensor records.
        for (int i = 181; i <= 185; i += 2)
            if ((page[i] + page[i + 1]) % 256 != 0x55) return true;
        return false;
    }
    public void Validate()
    {
        if (Page.Length != 256 || Count is < 1 or > 8 || Current >= Count || Hertz == 0 ||
            !Codec.Valid(Page[..2]) || !Codec.Valid(Page[2..4]) || !Codec.Valid(Page[4..6]))
            throw new InvalidDataException("滑鼠設定不完整，請重新連線");
        for (int start = 0; start < 256; start += 10)
            if (SuspectBlock(Page, start))
                throw new InvalidDataException("滑鼠設定不完整，請重新連線");
        foreach (int addr in new[] { 10, 171, 173, 175, 177, 225 })
            if (!Codec.Valid(Page[addr..(addr + 2)])) throw new InvalidDataException("效能設定檢查失敗");
        for (int i = 0; i < Count; i++)
        {
            int p = 12 + i * 4;
            if (!Codec.Valid(Page[p..(p + 4)]) || !Codec.Valid(Page[(p + 32)..(p + 36)]) ||
                Codec.Axis(Page, i) > 36000 || Codec.Axis(Page, i, 1) > 36000)
                throw new InvalidDataException($"第 {i + 1} 段資料異常，已停止寫入");
        }
    }
}

public sealed class MouseSession(ILink link) : IDisposable
{
    async Task<byte[]> Send(byte op, int addr = 0, int length = 0, params byte[] payload)
    {
        byte[] r = await link.Exchange(Codec.Frame(op, addr, length, payload));
        if (r.Length != 16 || r[0] != op || r[4] > 10 || Codec.Check(r, 8) != 0)
            throw new InvalidDataException("HID 回覆檢查失敗");
        if (r[1] != 0) throw new IOException($"裝置拒絕指令 0x{op:X2}");
        bool fullTail = addr == 250 && length == 6 && r[4] == 10;
        if (op == 8 && (r[2] != 0 || r[3] != addr || (r[4] != length && !fullTail)))
            throw new InvalidDataException("EEPROM 回覆位置或長度不符");
        return r;
    }

    async Task<int> Identify()
    {
        byte[] challenge = new byte[8];
        Random.Shared.NextBytes(challenge.AsSpan(0, 4));
        byte[] f = await Send(1, 0, 8, challenge);
        bool supported = link.Pid switch
        {
            0x1005 => f[11] is 2 or 3,
            0x1A05 => f[11] is 0 or 1 or 4 or 5,
            _ => false
        };
        if (!supported || f[9] != 118 || f[10] != 43)
            throw new InvalidDataException("僅支援 Dragonfly 3 Master，已停止操作");
        await Online();
        return f[11];
    }
    async Task Online()
    {
        byte[] reply = await Send(3);
        if (link.Pid == 0x1A05 && (reply[4] != 1 || reply[5] > 1))
            throw new InvalidDataException("HID 回覆檢查失敗");
        if (reply[5] != 1) throw new IOException("滑鼠休眠中，移動滑鼠即可喚醒");
    }
    async Task<byte[]> ReadBlock(int addr, int length)
    {
        try { return await Send(8, addr, length); }
        catch (OperationCanceledException) when (link.Pid == 0x1A05)
        {
            // Hid.Exchange uses cancellation for its per-report timeout.
            // Only EEPROM reads may retry. Never repeat a write after an unknown result.
            await Task.Delay(25);
            return await Send(8, addr, length);
        }
    }
    async Task<byte[]> Read(int start, int size)
    {
        byte[] data = new byte[size];
        for (int i = 0; i < size; i += 10)
        {
            int n = Math.Min(10, size - i);
            (await ReadBlock(start + i, n)).AsSpan(5, n).CopyTo(data.AsSpan(i));
        }
        return data;
    }
    public async Task<State> ReadFull()
    {
        int type = await Identify();
        byte[] profile = await Send(14);
        var page = await Read(0, 256);
        if (link.Pid == 0x1A05)
        {
            var suspect = Enumerable.Range(0, 26).Select(n => n * 10)
                .Where(start => State.SuspectBlock(page, start)).ToArray();
            if (suspect.Length > 5) throw new InvalidDataException("滑鼠設定不完整，請重新連線");
            foreach (int start in suspect)
            {
                int n = Math.Min(10, 256 - start);
                (await ReadBlock(start, n)).AsSpan(5, n).CopyTo(page.AsSpan(start));
                if (State.SuspectBlock(page, start))
                    throw new InvalidDataException("滑鼠設定不完整，請重新連線");
            }
        }
        byte[] battery = await Send(4);
        bool validBattery = battery[4] >= 2 && battery[5] <= 100 && battery[6] <= 1;
        State s = new(link.Pid, type, page, validBattery ? battery[5] : null,
            validBattery && battery[6] == 1, profile[4] >= 1 ? profile[5] : null);
        s.Validate();
        return s;
    }
    public async Task<State> Refresh(State last)
    {
        await Online();
        var page = last.Page.ToArray();
        (await Read(0, 6)).CopyTo(page, 0);
        var s = last with { Page = page };
        if (s.Count != last.Count) return await ReadFull();
        s.Validate();
        return s;
    }

    public async Task<State> ReadForBackup()
    {
        State first = await ReadFull();
        if (first.Profile == null) throw new InvalidDataException("無法確認設定檔，已停止操作");
        State second = await ReadFull();
        if (first.Pid != second.Pid || first.Type != second.Type || first.Profile != second.Profile ||
            !first.Page.SequenceEqual(second.Page))
            throw new InvalidDataException("設定已變更，請重新讀取後再試");
        return second;
    }
    public async Task<State> Change(State expected, int addr, byte[] value, Action<State> backup)
    {
        State s = await ReadForBackup();
        if (s.Pid != expected.Pid || s.Type != expected.Type || s.Profile != expected.Profile ||
            !s.Page.SequenceEqual(expected.Page))
            throw new InvalidDataException("設定已變更，請重新讀取後再試");
        if (!Codec.Valid(value) || addr < 0 || addr + value.Length > 256) throw new InvalidDataException();
        int v = value[0];
        bool allowed = value.Length == 2 && addr switch
        {
            0 => Codec.Rates.Any(h => Codec.RawHz(h) == v && h <= s.MaxHz),
            2 => v is >= 1 and <= 8 && v > s.Current,
            4 => v < s.Count,
            10 => v is 1 or 2,
            173 => Codec.Sleep.Contains(v),
            171 or 175 or 177 or 225 => v <= 1,
            _ => false
        };
        int stage = (addr - 12) % 32 / 4;
        if (value.Length == 4 && addr >= 12 && addr < 76 && addr % 4 == 0 && stage < s.Count)
        {
            allowed = addr >= 44 || value.SequenceEqual(Codec.Dpi(Codec.Decode(value), Codec.Decode(value, 1)));
        }
        if (!allowed) throw new InvalidDataException("設定超出此裝置支援的範圍");
        byte[] next = s.Page.ToArray(); value.CopyTo(next, addr);
        State updated = s with { Page = next };
        updated.Validate();
        if (next.SequenceEqual(s.Page)) return s;
        backup(s);
        await Online();
        await Send(7, addr, value.Length, value);
        if (!(await Read(addr, value.Length)).SequenceEqual(value))
            throw new IOException("寫入後讀回不符，請檢查備份");
        return updated;
    }
    public void Dispose() => link.Dispose();
}
