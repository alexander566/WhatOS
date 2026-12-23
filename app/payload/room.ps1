param([long]$Need, [switch]$Measure)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
if (-not ('WhatRoom' -as [type])) {
    Add-Type -TypeDefinition @'
using System; using System.Collections.Generic; using System.ComponentModel; using System.Runtime.InteropServices; using System.Text; using Microsoft.Win32.SafeHandles;
public static class WhatRoom {
 [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)] static extern SafeFileHandle CreateFile(string n, uint a, uint s, IntPtr p, uint c, uint f, IntPtr t);
 [DllImport("kernel32.dll", SetLastError=true)] static extern bool DeviceIoControl(SafeFileHandle h, uint c, byte[] i, int il, byte[] o, int ol, out int r, IntPtr ov);
 [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)] static extern bool GetDiskFreeSpace(string r, out uint spc, out uint bps, out uint fc, out uint tc);
 public static long Cluster, Total, Moved; public static int Files;
 public static HashSet<string> Stuck = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
 static SafeFileHandle vol; static string root;
 [StructLayout(LayoutKind.Sequential, Pack=4)] struct TP { public int Count; public long Luid; public int Attr; }
 [DllImport("kernel32.dll")] static extern IntPtr GetCurrentProcess();
 [DllImport("advapi32.dll")] static extern bool OpenProcessToken(IntPtr p, int a, out IntPtr t);
 [DllImport("advapi32.dll", CharSet=CharSet.Unicode)] static extern bool LookupPrivilegeValue(string s, string n, out long l);
 [DllImport("advapi32.dll")] static extern bool AdjustTokenPrivileges(IntPtr t, bool d, ref TP n, int l, IntPtr p, IntPtr r);
 static void Priv(string n) { IntPtr t; if (!OpenProcessToken(GetCurrentProcess(), 0x28, out t)) return; var p = new TP(); p.Count = 1; p.Attr = 2; if (LookupPrivilegeValue(null, n, out p.Luid)) AdjustTokenPrivileges(t, false, ref p, 0, IntPtr.Zero, IntPtr.Zero); }
 public static void Open(string d) {
  Priv("SeBackupPrivilege"); Priv("SeRestorePrivilege"); Priv("SeManageVolumePrivilege");
  uint s, b, f, t; root = d;
  if (!GetDiskFreeSpace(d + "\\", out s, out b, out f, out t)) throw new Win32Exception();
  Cluster = (long)s * b;
  vol = CreateFile("\\\\.\\" + d, 0xC0000000, 3, IntPtr.Zero, 3, 0, IntPtr.Zero);
  if (vol.IsInvalid) throw new Win32Exception();
 }
 public static void Close() { if (vol != null) vol.Dispose(); }
 static byte[] Bitmap() {
  var o = new byte[64 << 20]; int r;
  if (!DeviceIoControl(vol, 0x9006F, new byte[8], 8, o, o.Length, out r, IntPtr.Zero)) throw new Win32Exception();
  Total = BitConverter.ToInt64(o, 8);
  var m = new byte[r - 16]; Buffer.BlockCopy(o, 16, m, 0, m.Length); return m;
 }
 static bool Used(byte[] m, long c) { return (m[c >> 3] & (1 << (int)(c & 7))) != 0; }
 static List<long[]> Runs(byte[] m, long a, long b, bool used) {
  var l = new List<long[]>(); long s = -1;
  for (long c = a; c < b; c++) {
   if (s < 0 && (c & 7) == 0 && c + 8 <= b && m[c >> 3] == (used ? 0 : 255)) { c += 7; continue; }
   if (Used(m, c) == used) { if (s < 0) s = c; } else if (s >= 0) { l.Add(new[] { s, c - s }); s = -1; }
  }
  if (s >= 0) l.Add(new[] { s, b - s });
  return l;
 }
 static List<KeyValuePair<string, uint>> Names(List<long> cl) {
  var res = new List<KeyValuePair<string, uint>>(); var seen = new HashSet<string>();
  for (int k = 0; k < cl.Count; k += 512) {
   int n = Math.Min(512, cl.Count - k);
   var i = new byte[8 + n * 8]; BitConverter.GetBytes(n).CopyTo(i, 4);
   for (int j = 0; j < n; j++) BitConverter.GetBytes(cl[k + j]).CopyTo(i, 8 + j * 8);
   var o = new byte[2 << 20]; int r;
   bool ok = DeviceIoControl(vol, 0x901FC, i, i.Length, o, o.Length, out r, IntPtr.Zero);
   if (!ok && Marshal.GetLastWin32Error() != 234) continue;
   int off = BitConverter.ToInt32(o, 0); int cnt = BitConverter.ToInt32(o, 4);
   for (int j = 0; j < cnt && off > 0 && off + 24 < o.Length; j++) {
    int nx = BitConverter.ToInt32(o, off); uint fl = BitConverter.ToUInt32(o, off + 4);
    int e = off + 24; while (e + 1 < o.Length && (o[e] != 0 || o[e + 1] != 0)) e += 2;
    var nm = Encoding.Unicode.GetString(o, off + 24, e - off - 24);
    if (nm.Length > 0 && seen.Add(nm)) res.Add(new KeyValuePair<string, uint>(nm, fl));
    if (nx == 0) break; off += nx;
   }
  }
  return res;
 }
 static List<long[]> Extents(SafeFileHandle h) {
  var l = new List<long[]>(); long v = 0;
  while (true) {
   var o = new byte[65536]; int r;
   bool ok = DeviceIoControl(h, 0x90073, BitConverter.GetBytes(v), 8, o, o.Length, out r, IntPtr.Zero);
   int e = Marshal.GetLastWin32Error();
   if (!ok && e != 234) return l;
   int n = BitConverter.ToInt32(o, 0); long s = BitConverter.ToInt64(o, 8);
   for (int k = 0; k < n; k++) { long nv = BitConverter.ToInt64(o, 16 + k * 16), lc = BitConverter.ToInt64(o, 24 + k * 16); l.Add(new[] { s, lc, nv - s }); s = nv; }
   if (ok || n == 0) return l; v = s;
  }
 }
 static bool Move(SafeFileHandle h, long vcn, long lcn, int n) {
  var i = new byte[32]; int r;
  BitConverter.GetBytes(h.DangerousGetHandle().ToInt64()).CopyTo(i, 0); BitConverter.GetBytes(vcn).CopyTo(i, 8); BitConverter.GetBytes(lcn).CopyTo(i, 16); BitConverter.GetBytes(n).CopyTo(i, 24);
  return DeviceIoControl(vol, 0x90074, i, 32, null, 0, out r, IntPtr.Zero);
 }
 static SafeFileHandle OpenStream(string n) { return CreateFile("\\\\?\\" + root + (n.EndsWith("::$DATA") ? n.Substring(0, n.Length - 7) : n), 0x100080, 7, IntPtr.Zero, 3, 0x02200000, IntPtr.Zero); }
 public static int MoveTo(string path, long lcn) {
  using (var h = OpenStream(path)) { if (h.IsInvalid) return Marshal.GetLastWin32Error(); var x = Extents(h); if (x.Count == 0) return -1; return Move(h, x[0][0], lcn, (int)x[0][2]) ? 0 : Marshal.GetLastWin32Error(); }
 }
 static long usnMax, usnDelta;
 public static bool UsnOff() {
  var o = new byte[80]; int r;
  if (!DeviceIoControl(vol, 0x900F4, null, 0, o, o.Length, out r, IntPtr.Zero)) return false;
  usnMax = BitConverter.ToInt64(o, 40); usnDelta = BitConverter.ToInt64(o, 48);
  var i = new byte[16]; Buffer.BlockCopy(o, 0, i, 0, 8); i[8] = 3;
  if (!DeviceIoControl(vol, 0x900F8, i, 16, null, 0, out r, IntPtr.Zero)) { usnMax = 0; throw new Win32Exception(); }
  return true;
 }
 public static bool UsnOn() {
  if (usnMax == 0) return true;
  var i = new byte[16]; int r; BitConverter.GetBytes(usnMax).CopyTo(i, 0); BitConverter.GetBytes(usnDelta).CopyTo(i, 8);
  bool ok = DeviceIoControl(vol, 0x900E7, i, 16, null, 0, out r, IntPtr.Zero); if (ok) usnMax = 0; return ok;
 }
 public static long FreeNearEnd() { var m = Bitmap(); for (long c = Total - 2; c > 0; c--) if (!Used(m, c)) return c; return -1; }
 public static long UsedFrom(long cut) { long n = 0; foreach (var r in Runs(Bitmap(), cut, Total, true)) n += r[1]; return n; }
 public static long Pass(long cut) {
  Stuck.Clear();
  var m = Bitmap(); long moved = 0;
  var q = new List<long>();
  foreach (var r in Runs(m, cut, Total, true)) { for (long c = r[0]; c < r[0] + r[1]; c += 256) q.Add(c); q.Add(r[0] + r[1] - 1); }
  if (q.Count == 0) return 0;
  var free = Runs(m, 0, cut, false); free.Sort(delegate(long[] a, long[] b) { return b[1].CompareTo(a[1]); });
  int fi = 0;
  foreach (var kv in Names(q)) {
   if ((kv.Value & 0xF) != 0) { Stuck.Add(kv.Key); continue; }
   using (var h = OpenStream(kv.Key)) {
    if (h.IsInvalid) { Stuck.Add(kv.Key); continue; }
    bool bad = false, any = false;
    foreach (var x in Extents(h)) {
     if (x[1] < 0 || x[1] + x[2] <= cut) continue;
     long v = x[0], left = x[2];
     if (x[1] < cut) { long sk = (cut - x[1]) & ~15L; v += sk; left -= sk; }
     while (left > 0 && fi < free.Count) {
      var f = free[fi]; if (f[1] < 1) { fi++; continue; }
      int n = (int)Math.Min(Math.Min(left, f[1]), 16384);
      if (n < left && n > 16) n &= ~15;
      if (Move(h, v, f[0], n)) { f[0] += n; f[1] -= n; v += n; left -= n; moved += n; any = true; }
      else {
       int e = Marshal.GetLastWin32Error();
       if (e == 5 && f[1] > n) { f[0] += n; f[1] -= n; if (++fails > 200) { bad = true; break; } continue; }
       bad = true; break;
      }
     }
     if (left > 0) bad = true;
    }
    fails = 0;
    if (any) Files++;
    if (bad) Stuck.Add(kv.Key);
   }
  }
  Moved += moved; return moved;
 }
 static int fails;
}
'@
}
$c = Get-Partition -DriveLetter C
$want = $Need + 2GB
function Room { $c.Size - (Get-PartitionSupportedSize -DriveLetter C).SizeMin }
function Freeable { (Get-Volume -DriveLetter C).SizeRemaining }
$room = Room
$err = ''; $usn = 0
if ($room -lt $want -and -not $Measure -and (Freeable) -gt $want + 1GB) {
    $id = (Get-Volume -DriveLetter C).UniqueId
    foreach ($s in @(Get-CimInstance Win32_ShadowCopy -EA 0 | ? { $_.VolumeName -eq $id })) { try { $s | Remove-CimInstance -EA Stop } catch { $err = "restore points: $($_.Exception.Message)" } }
    try {
        [WhatRoom]::Open('C:')
        for ($try = 0; $try -lt 3 -and $room -lt $want; $try++) {
            $null = [WhatRoom]::UsedFrom([long]0)
            $cut = [WhatRoom]::Total - [long][math]::Ceiling(($want + 256MB * ($try + 1)) / [WhatRoom]::Cluster)
            for ($i = 0; $i -lt 6; $i++) { if ([WhatRoom]::Pass($cut) -eq 0) { break } }
            if (@([WhatRoom]::Stuck) -match '\$UsnJrnl') {
                try { if ([WhatRoom]::UsnOff()) { $usn++; for ($i = 0; $i -lt 3; $i++) { if ([WhatRoom]::Pass($cut) -eq 0) { break } } } }
                catch { $err = "change journal: $($_.Exception.Message)" } finally { if (-not [WhatRoom]::UsnOn()) { $err = 'change journal not made again' } }
            }
            $room = Room
        }
    } catch { $err = $_.Exception.Message } finally { [WhatRoom]::Close() }
}
$stuck = @([WhatRoom]::Stuck | ? { $_ -notmatch '^\\\$' } | % { $_ -replace '::?\$.*$', '' } | select -Unique -First 3)
[pscustomobject]@{ room = $room; min = $c.Size - $room; ok = ($room -ge $want); movedMB = [math]::Round([WhatRoom]::Moved * [WhatRoom]::Cluster / 1MB); files = [WhatRoom]::Files; stuck = $stuck; sys = @([WhatRoom]::Stuck | ? { $_ -match '^\\\$' }); usn = $usn; err = $err } | ConvertTo-Json -Compress
