# Metro Exodus: fix the "flashlight won't charge" bug without losing progress.
# Easiest: double-click "Fix my saves.bat". It looks first and asks before changing anything.
param([string]$Folder)
$ErrorActionPreference = 'Stop'

Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.IO;
using System.Text;
using System.Text.RegularExpressions;

public class MetroResult { public byte[] Data; public string[] Devices; }

public static class MetroSave
{
    class Block { public int Pos, Packed, Size, At; }
    class Save { public int Start; public List<Block> Blocks = new List<Block>(); public byte[] Data; }

    // Each pattern: power multiplier, then group 1 = [saved state][force_power_off = 1]...
    const string Flags = @"\x00\x00.[\x3f\x40]([\x01\x02]\x01";
    static readonly string[] Names = { "flashlight", "charger", "night vision", "map tablet" };
    static readonly string[] Patterns = {
        Flags + @")\x00\x00\x0c\x42",
        Flags + @"....)\x00\x00\x80\x3f\x00\x00\x00\x00",
        Flags + @")\x04[\x00-\x04]",
        Flags + @")\x01(?:\x00{5}|.\x00\x00\x00[a-z0-9_]{4})" };
    // Release the switch. The charger also gets a full battery (1.0).
    static readonly byte[][] Values = {
        new byte[] { 0, 0 }, new byte[] { 0, 0, 0, 0, 0x80, 0x3f }, new byte[] { 0, 0 }, new byte[] { 0, 0 } };

    static void Need(bool ok, string why) { if (!ok) throw new InvalidDataException(why); }

    static int I32(byte[] b, int o)
    {
        int v = BitConverter.ToInt32(b, o);
        Need(v >= 0 && v < 0x20000000, "unexpected size");
        return v;
    }

    static uint Crc(byte[] b, int n)
    {
        uint[] t = new uint[256];
        for (uint i = 0; i < 256; i++) {
            uint c = i;
            for (int k = 0; k < 8; k++) c = (c & 1) != 0 ? 0xEDB88320u ^ (c >> 1) : c >> 1;
            t[i] = c;
        }
        uint r = 0xFFFFFFFFu;
        for (int i = 0; i < n; i++) r = t[(r ^ b[i]) & 255] ^ (r >> 8);
        return ~r;
    }

    static int Len(byte[] s, ref int i, int n)
    {
        if (n == 15) { int b; do { b = s[i++]; n += b; } while (b == 255); }
        return n;
    }

    // Decode one raw LZ4 block into d at o. Returns the end offset in s.
    static int Unpack(byte[] s, int i, byte[] d, int o, int size)
    {
        int end = o + size;
        while (true) {
            int tok = s[i++];
            int n = Len(s, ref i, tok >> 4);
            Need(o + n <= end, "bad packed data");
            Buffer.BlockCopy(s, i, d, o, n); i += n; o += n;
            if (o == end) return i;
            int dist = s[i] | s[i + 1] << 8; i += 2;
            Need(dist > 0 && dist <= o, "bad packed data");
            n = Len(s, ref i, tok & 15) + 4;
            Need(o + n <= end, "bad packed data");
            for (; n > 0; n--, o++) d[o] = d[o - dist];
        }
    }

    static void Extra(List<byte> o, int x) { for (; x >= 255; x -= 255) o.Add(255); o.Add((byte)x); }

    static void Emit(List<byte> o, byte[] s, int from, int to, int match, int dist)
    {
        int n = to - from;
        o.Add((byte)(Math.Min(n, 15) << 4 | (match > 0 ? Math.Min(match - 4, 15) : 0)));
        if (n >= 15) Extra(o, n - 15);
        for (int i = from; i < to; i++) o.Add(s[i]);
        if (match > 0) {
            o.Add((byte)dist); o.Add((byte)(dist >> 8));
            if (match >= 19) Extra(o, match - 19);
        }
    }

    // Simple greedy LZ4 block encoder.
    static byte[] Pack(byte[] s)
    {
        List<byte> o = new List<byte>();
        Dictionary<uint, int> seen = new Dictionary<uint, int>();
        int i = 0, start = 0, n = s.Length;
        while (i < n - 12) {
            uint key = BitConverter.ToUInt32(s, i);
            int p; bool hit = seen.TryGetValue(key, out p);
            seen[key] = i;
            if (!hit || i - p > 65535) { i++; continue; }
            int e = i + 4;
            while (e < n - 5 && s[e] == s[e - i + p]) e++;
            Emit(o, s, start, i, e - i, i - p);
            for (int j = i + 1; j < Math.Min(e, n - 12); j++) seen[BitConverter.ToUInt32(s, j)] = j;
            i = start = e;
        }
        Emit(o, s, start, n, 0, 0);
        return o.ToArray();
    }

    static Save Parse(byte[] b)
    {
        Need(b.Length > 80, "too small");
        int end = b.Length - 4, total;
        Need(Crc(b, end) == BitConverter.ToUInt32(b, end), "damaged: checksum mismatch");
        Save r = new Save();
        string head = Encoding.ASCII.GetString(b, 0, 4);
        if (head == "DEZP") {                   // quick save / autosave
            Need(BitConverter.ToUInt32(b, 4) == 0xB59D5186u, "unknown version");
            r.Start = end - I32(b, 52); total = I32(b, 44);
            Need(r.Start == 56 + I32(b, 28) + I32(b, 40), "unexpected layout");
        } else {
            Need(head == "artm", "not a Metro Exodus save");   // chapter save
            int k = 4;
            while (k < 96 && BitConverter.ToUInt32(b, k) != 0x9DB9ABBAu) k++;
            Need(k < 96 && k + 12 < end, "unexpected layout");
            r.Start = k + 4; total = I32(b, r.Start + 4);
        }
        r.Data = new byte[total];
        int q = r.Start, at = 0;
        while (q < end) {
            Block x = new Block { Pos = q, Packed = I32(b, q), Size = I32(b, q + 4), At = at };
            Need(x.Size <= total - at, "unexpected data size");
            Need(Unpack(b, q + 8, r.Data, at, x.Size) == q + x.Packed, "unexpected block size");
            r.Blocks.Add(x); q += x.Packed; at += x.Size;
        }
        Need(q == end && at == total, "unexpected data size");
        return r;
    }

    // Data is null when nothing is stuck.
    public static MetroResult Repair(byte[] b)
    {
        Save s = Parse(b);
        byte[] fix = (byte[])s.Data.Clone();
        string text = Encoding.GetEncoding(28591).GetString(s.Data);   // one char per byte
        List<string> names = new List<string>();
        for (int k = 0; k < Names.Length; k++) {
            MatchCollection m = Regex.Matches(text, Patterns[k], RegexOptions.Singleline | RegexOptions.CultureInvariant);
            Need(m.Count < 2, "ambiguous match for " + Names[k]);
            if (m.Count == 0) continue;
            Buffer.BlockCopy(Values[k], 0, fix, m[0].Groups[1].Index, Values[k].Length);
            names.Add(Names[k]);
        }
        MetroResult r = new MetroResult { Devices = names.ToArray() };
        if (names.Count == 0) return r;
        Need(names.Contains("flashlight") && names.Contains("charger"), "only a partial match: " + string.Join(", ", r.Devices));

        MemoryStream o = new MemoryStream();
        o.Write(b, 0, s.Start);
        byte[] work = (byte[])fix.Clone();
        foreach (Block x in s.Blocks) {         // keep every block that still unpacks correctly
            byte[] want = new byte[x.Size];
            Buffer.BlockCopy(fix, x.At, want, 0, x.Size);
            bool same = true;
            try { Unpack(b, x.Pos + 8, work, x.At, x.Size); } catch (InvalidDataException) { same = false; }
            for (int i = 0; same && i < x.Size; i++) same = work[x.At + i] == want[i];
            Buffer.BlockCopy(want, 0, work, x.At, x.Size);
            if (same) { o.Write(b, x.Pos, x.Packed); continue; }
            byte[] p = Pack(want);
            o.Write(BitConverter.GetBytes(p.Length + 8), 0, 4);
            o.Write(BitConverter.GetBytes(x.Size), 0, 4);
            o.Write(p, 0, p.Length);
        }
        o.Write(new byte[4], 0, 4);
        byte[] f = o.ToArray();
        if (f[0] == (byte)'D') Buffer.BlockCopy(BitConverter.GetBytes(f.Length - 4 - s.Start), 0, f, 52, 4);
        Buffer.BlockCopy(BitConverter.GetBytes(Crc(f, f.Length - 4)), 0, f, f.Length - 4, 4);
        Need(Same(Parse(f).Data, fix), "self-test failed");
        r.Data = f;
        return r;
    }

    public static bool Same(byte[] a, byte[] b)
    {
        if (a.Length != b.Length) return false;
        for (int i = 0; i < a.Length; i++) if (a[i] != b[i]) return false;
        return true;
    }
}
'@

function Assert-GameClosed {
    if (Get-Process | Where-Object { $_.ProcessName -like "MetroExodus*" }) { throw 'Metro Exodus is running. Please close it and try again.' }
}

try {
    Write-Host "`nMetro Exodus power fix`n" -ForegroundColor Cyan
    if (-not $Folder) {
        $key = Get-Item 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders'
        $saved = $key.GetValue('{4C5C32FF-BB9D-43B0-B5B4-2D72E54EAAA4}')
        if (-not $saved) { $saved = Join-Path $env:USERPROFILE 'Saved Games' }
        $Folder = Join-Path $saved 'Metro Exodus'
    }
    if (-not (Test-Path -LiteralPath $Folder -PathType Container)) {
        throw "No save folder at $Folder. Drag your save folder onto 'Fix my saves.bat' instead."
    }
    $Folder = (Get-Item -LiteralPath $Folder).FullName.TrimEnd('\')
    Write-Host "Looking in $Folder"

    $stuck = @()
    $files = @(Get-ChildItem -LiteralPath $Folder -Recurse -File | Where-Object { $_.Name -like 'm3_*' } | Sort-Object LastWriteTime)
    if (-not $files) { throw 'No Metro Exodus saves found there.' }
    foreach ($f in $files) {
        try {
            $old = [IO.File]::ReadAllBytes($f.FullName)
            $r = [MetroSave]::Repair($old)
        } catch {
            Write-Host "  SKIPPED  $($f.Name) ($($_.Exception.GetBaseException().Message))" -ForegroundColor Yellow
            continue
        }
        if ($r.Data) {
            Write-Host "  STUCK    $($f.Name): $($r.Devices -join ', ')" -ForegroundColor Red
            $stuck += [pscustomobject]@{ File = $f; Old = $old; New = $r.Data }
        } else { Write-Host "  ok       $($f.Name)" -ForegroundColor Green }
    }
    if (-not $stuck) { Write-Host "`nNo stuck saves found. Nothing was changed."; exit 0 }

    Write-Host "`n$($stuck.Count) stuck save(s) found. The originals will be backed up first."
    if ((Read-Host 'Repair now? (Y/N)').Trim() -notmatch '^y(es)?$') { Write-Host 'Nothing was changed.'; exit 0 }
    Assert-GameClosed

    $backup = Join-Path (Split-Path $Folder) ('Metro Exodus power fix backup ' + (Get-Date -Format 'yyyy-MM-dd HH-mm-ss'))
    foreach ($s in $stuck) {                    # back up everything before writing anything
        $to = $backup + $s.File.FullName.Substring($Folder.Length)
        [void][IO.Directory]::CreateDirectory((Split-Path $to))
        [IO.File]::Copy($s.File.FullName, $to)
        if (-not [MetroSave]::Same([IO.File]::ReadAllBytes($to), $s.Old)) { throw 'A save changed or the backup failed. Nothing was repaired.' }
    }
    Assert-GameClosed
    $time = (Get-Date).AddSeconds(-2 * $stuck.Count)
    foreach ($s in $stuck) {                    # oldest first, so Continue still picks the newest
        try {
            [IO.File]::WriteAllBytes($s.File.FullName, $s.New)
            if (-not [MetroSave]::Same([IO.File]::ReadAllBytes($s.File.FullName), $s.New)) { throw 'the written file differs' }
            [IO.File]::SetLastWriteTime($s.File.FullName, $time)
        } catch { throw "Writing $($s.File.Name) failed. Restore your saves from: $backup" }
        $time = $time.AddSeconds(2)
    }
    Write-Host "`nDone! Repaired $($stuck.Count) save(s)." -ForegroundColor Green
    Write-Host "Originals: $backup"
    Write-Host 'If Steam reports a cloud conflict, keep the LOCAL files.'
} catch {
    Write-Host "`nStopped: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
