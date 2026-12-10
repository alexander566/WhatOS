if($env:USERNAME -like 'defaultuser*'){ exit }
$d='C:\Windows\WhatOS'; $st='C:\Users\Public\WhatOS'
New-Item -ItemType Directory $st -Force -EA 0 | Out-Null
$l="$st\prep.log"; "prep start $(whoami) $(Get-Date)" | Add-Content $l
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$bg=[Drawing.Color]::FromArgb(11,15,20); $ink=[Drawing.Color]::FromArgb(233,238,245); $mut=[Drawing.Color]::FromArgb(134,150,171)
$acc=[Drawing.Color]::FromArgb(76,141,255); $ok=[Drawing.Color]::FromArgb(63,203,138); $line=[Drawing.Color]::FromArgb(38,49,66)
$f=New-Object Windows.Forms.Form; $f.FormBorderStyle='None'; $f.WindowState='Maximized'; $f.TopMost=$true; $f.BackColor=$bg; $f.ShowInTaskbar=$false
$sw=[Windows.Forms.Screen]::PrimaryScreen.Bounds.Width; $sh=[Windows.Forms.Screen]::PrimaryScreen.Bounds.Height; $k=[math]::Max(0.8,$sh/900)
function F($sz,$b){ New-Object Drawing.Font($(if($b){'Segoe UI Semibold'}else{'Segoe UI'}),[single]($sz*$k),[Drawing.FontStyle]::Regular,[Drawing.GraphicsUnit]::Pixel) }
function Lb($txt,$x,$y,$font,$col){ $o=New-Object Windows.Forms.Label; $o.Text=$txt; $o.ForeColor=$col; $o.BackColor=$bg; $o.Font=$font; $o.AutoSize=$true; $o.Location=New-Object Drawing.Point([int]$x,[int]$y); $f.Controls.Add($o); $o }
if(Test-Path "$d\logo.png"){ $pb=New-Object Windows.Forms.PictureBox; $pb.Image=[Drawing.Image]::FromFile("$d\logo.png"); $pb.SizeMode='Zoom'; $pb.Size=New-Object Drawing.Size([int](28*$k),[int](28*$k)); $pb.Location=New-Object Drawing.Point([int](28*$k),[int](28*$k)); $f.Controls.Add($pb) }
[void](Lb 'WhatOS' (62*$k) (29*$k) (F 15 1) $ink)
$cw=560*$k; $cx=($sw-$cw)/2; $y=$sh/2-190*$k
[void](Lb 'Getting your PC ready' $cx $y (F 30 1) $ink)
[void](Lb 'This runs once. Your PC restarts when it is done.' ($cx+2) ($y+52*$k) (F 16 0) $mut)
$steps=@('Connect to the internet','Install drivers')
if(Test-Path "$d\edge.want"){ $steps+='Remove Edge' }
if(Test-Path "$d\apps.txt"){ $steps+='Install your apps' }
$steps+='Finish'
$dots=@(); $names=@(); $y+=110*$k
foreach($s in $steps){ $dots+=Lb ([char]0x25CF) $cx ($y-2*$k) (F 18 0) $line; $names+=Lb $s ($cx+34*$k) $y (F 18 0) $mut; $y+=46*$k }
$status=Lb '' ($cx+34*$k) ($y+4*$k) (F 15 0) $mut
[void](Lb "Don't turn off the PC" (28*$k) ($sh-48*$k) (F 14 0) $mut)
Add-Type -Namespace W -Name E -MemberDefinition '[DllImport("kernel32.dll",SetLastError=true)] public static extern System.IntPtr OpenEvent(uint a,bool i,string n); [DllImport("kernel32.dll")] public static extern bool SetEvent(System.IntPtr h);'
$h=[W.E]::OpenEvent(2,$false,'ShellDesktopSwitchEvent'); "switchevent $h $([W.E]::SetEvent($h))" | Add-Content $l
$f.Show(); $f.Activate()
function Pump($ms){ $t=[Environment]::TickCount; do { [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 100 } while([Environment]::TickCount-$t -lt $ms) }
function Step($name){ $i=[array]::IndexOf($steps,$name); for($j=0;$j -lt $steps.Count;$j++){ if($j -lt $i){ $dots[$j].ForeColor=$ok; $names[$j].ForeColor=$ink } elseif($j -eq $i){ $dots[$j].ForeColor=$acc; $names[$j].ForeColor=$ink } }; $status.Text=''; "step $name" | Add-Content $l; Pump 50 }
function Say($m){ if($status.Text -ne $m){ $status.Text=$m; "$m" | Add-Content $l }; Pump 50 }

Step 'Connect to the internet'
function Online { try { $c=New-Object Net.Sockets.TcpClient; $a=$c.BeginConnect('1.1.1.1',443,$null,$null); $r=$a.AsyncWaitHandle.WaitOne(3000) -and $c.Connected; $c.Close(); $r } catch { $false } }
$n=Online
if(-not $n){
 Say 'Plug in a cable, share your phone over USB, or pick a Wi-Fi network.'
 $wl=New-Object Windows.Forms.ListBox; $wl.Font=F 16 0; $wl.BackColor=[Drawing.Color]::FromArgb(24,32,43); $wl.ForeColor=$ink; $wl.BorderStyle='None'; $wl.Location=New-Object Drawing.Point([int]($cx+34*$k),[int]($status.Bottom+14*$k)); $wl.Size=New-Object Drawing.Size([int]($cw-34*$k),[int](170*$k)); $f.Controls.Add($wl)
 $pw=New-Object Windows.Forms.TextBox; $pw.Font=F 16 0; $pw.UseSystemPasswordChar=$true; $pw.BackColor=[Drawing.Color]::FromArgb(24,32,43); $pw.ForeColor=$ink; $pw.BorderStyle='FixedSingle'; $pw.Location=New-Object Drawing.Point([int]($cx+34*$k),[int]($wl.Bottom+12*$k)); $pw.Width=[int]($cw-180*$k); $f.Controls.Add($pw)
 $cb=New-Object Windows.Forms.Button; $cb.Text='Connect'; $cb.Font=F 15 1; $cb.FlatStyle='Flat'; $cb.FlatAppearance.BorderSize=0; $cb.BackColor=$acc; $cb.ForeColor=[Drawing.Color]::FromArgb(6,16,31); $cb.Location=New-Object Drawing.Point([int]($pw.Right+12*$k),[int]$pw.Top); $cb.Size=New-Object Drawing.Size([int](130*$k),[int]$pw.Height); $f.Controls.Add($cb)
 $script:want=$null
 $cb.Add_Click({ if($wl.SelectedItem){ $script:want=@($wl.SelectedItem, $pw.Text) } })
 $last=0
 while(-not $n){
  if([Environment]::TickCount-$last -gt 10000){
   $last=[Environment]::TickCount
   $ss=@(netsh wlan show networks | ? { $_ -match '^SSID \d+ : (.+)$' } | % { $Matches[1].Trim() } | ? { $_ } | select -Unique)
   $sel=$wl.SelectedItem; $wl.BeginUpdate(); $wl.Items.Clear(); foreach($x in $ss){ [void]$wl.Items.Add($x) }; if($sel -and $ss -contains $sel){ $wl.SelectedItem=$sel }; $wl.EndUpdate()
  }
  if($script:want){
   $ssid=$script:want[0]; $key=$script:want[1]; $script:want=$null
   $e=[Security.SecurityElement]::Escape($ssid); $kx=[Security.SecurityElement]::Escape($key)
   $sec=if($key){ "<security><authEncryption><authentication>WPA2PSK</authentication><encryption>AES</encryption><useOneX>false</useOneX></authEncryption><sharedKey><keyType>passPhrase</keyType><protected>false</protected><keyMaterial>$kx</keyMaterial></sharedKey></security>" } else { '<security><authEncryption><authentication>open</authentication><encryption>none</encryption><useOneX>false</useOneX></authEncryption></security>' }
   $x="<?xml version=`"1.0`"?><WLANProfile xmlns=`"http://www.microsoft.com/networking/WLAN/profile/v1`"><name>$e</name><SSIDConfig><SSID><name>$e</name></SSID></SSIDConfig><connectionType>ESS</connectionType><connectionMode>auto</connectionMode><MSM>$sec</MSM></WLANProfile>"
   $pf="$env:TEMP\whatos-wifi.xml"; Set-Content $pf $x -Encoding UTF8
   netsh wlan add profile filename="$pf" user=current | Out-Null; Remove-Item $pf -Force
   netsh wlan connect name="$ssid" | Out-Null
   Say "Connecting to $ssid"; "wifi try $ssid" | Add-Content $l
   for($i=0;$i -lt 20 -and -not $n;$i++){ Pump 1000; $n=Online }
   if(-not $n){ Say "Could not connect to $ssid. Check the password and try again." }
  }
  Pump 500
  if(-not $n -and [Environment]::TickCount % 3000 -lt 600){ $n=Online }
 }
 $wl.Visible=$false; $pw.Visible=$false; $cb.Visible=$false
}
"net $n" | Add-Content $l
Step 'Install drivers'
for($i=0;$i -lt 7200 -and -not (Test-Path "$st\wu.done");$i++){ $m=Get-Content "$st\wu.status" -EA 0 | select -First 1; if($m){ Say $m }; Pump 1000 }
"wu done $(Test-Path "$st\wu.done")" | Add-Content $l
if(Test-Path "$d\edge.want"){
 Step 'Remove Edge'
 for($i=0;$i -lt 180 -and -not (Test-Path "$d\edge.done");$i++){ Pump 5000 }
 "edge done $(Test-Path "$d\edge.done")" | Add-Content $l
}
if(Test-Path "$d\apps.txt"){
 Step 'Install your apps'
 for($i=0;$i -lt 2400 -and -not (Test-Path "$st\apps.done");$i++){ $m=Get-Content "$st\apps.status" -EA 0 | select -First 1; if($m){ Say $m }; Pump 1000 }
 "apps admin done $(Test-Path "$st\apps.done")" | Add-Content $l
 if((Get-Content "$d\apps.txt") -match '\|user\|'){
  $u=Start-Process powershell -ArgumentList "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File $d\apps.ps1 -Mode user" -PassThru
  while(-not $u.HasExited){ $m=Get-Content "$st\apps.status" -EA 0 | select -First 1; if($m){ Say $m }; Pump 1000 }
  "apps user done" | Add-Content $l
 }
 $miss=@(Get-Content "$st\apps.failed" -EA 0 | ? { $_ })
 if($miss.Count){ Say ("Not installed: " + ($miss -join ', ') + ". Open WhatOS > Apps to try again."); Pump 20000 }
}
Step 'Finish'
Say 'Restarting'
$o="$st\verify.txt"
"procs $((Get-Process).Count) svchost $((Get-Process svchost).Count) svcrun $((Get-Service|?{$_.Status -eq 'Running'}).Count) ramMB $([int]((Get-CimInstance Win32_OperatingSystem|%{$_.TotalVisibleMemorySize-$_.FreePhysicalMemory})/1KB))" | Set-Content $o
"defdir $(Test-Path 'C:\Program Files\Windows Defender') edge $(Test-Path "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe") webview2 $(Test-Path "${env:ProgramFiles(x86)}\Microsoft\EdgeWebView")" | Add-Content $o
Get-Content "$st\apps-*.log" -EA 0 | Add-Content $o
if(Test-Path "$d\report.url"){ try { $u=(Get-Content "$d\report.url" | select -First 1).Trim(); $b=(Get-Content $o, $l, "$st\updates.log", "$st\apps-*.log", "$d\edge.log", C:\whatos-post.txt -EA 0 | Out-String); Invoke-WebRequest $u -Method Post -Body $b -UseBasicParsing -TimeoutSec 20 | Out-Null } catch {} }
try {
 $wp='C:\Windows\Web\Wallpaper\WhatOS\whatos.jpg'
 if(Test-Path $wp){
  Set-ItemProperty 'HKCU:\Control Panel\Desktop' WallPaper $wp; Set-ItemProperty 'HKCU:\Control Panel\Desktop' WallpaperStyle '10'; Set-ItemProperty 'HKCU:\Control Panel\Desktop' TileWallpaper '0'
  Add-Type -Namespace W -Name P -MemberDefinition '[DllImport("user32.dll",CharSet=CharSet.Unicode)] public static extern int SystemParametersInfo(int a,int b,string c,int d);'
  "wallpaper $([W.P]::SystemParametersInfo(20,0,$wp,3))" | Add-Content $l
 }
 New-Item 'HKCU:\Software\Microsoft\Windows\CurrentVersion\RunOnce' -Force -EA 0 | Out-Null
 Set-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\RunOnce' WhatOSDesk 'conhost.exe --headless powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\Windows\WhatOS\desk.ps1'
 "desk runonce set" | Add-Content $l
} catch { "desktop: $($_.Exception.Message)" | Add-Content $l }
try {
 $g=Get-Content "$d\region.txt" -EA 0 | select -First 1
 if($g){ Set-WinHomeLocation -GeoId ([int]$g); "geo $g" | Add-Content $l }
 Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices;
public static class Hz {
 [StructLayout(LayoutKind.Sequential, CharSet=CharSet.Unicode)] public struct DD { public int cb; [MarshalAs(UnmanagedType.ByValTStr, SizeConst=32)] public string Name; [MarshalAs(UnmanagedType.ByValTStr, SizeConst=128)] public string Str; public int Flags; [MarshalAs(UnmanagedType.ByValTStr, SizeConst=128)] public string Id; [MarshalAs(UnmanagedType.ByValTStr, SizeConst=128)] public string Key; }
 [StructLayout(LayoutKind.Sequential, CharSet=CharSet.Unicode)] public struct DM { [MarshalAs(UnmanagedType.ByValTStr, SizeConst=32)] public string Dev; public short SpecV, DrvV, Size, DrvX; public int Fields, X, Y, Orient, Fixed; public short Color, Duplex, YRes, TT, Collate; [MarshalAs(UnmanagedType.ByValTStr, SizeConst=32)] public string Form; public short LogPx; public int Bpp, W, H, DFlags, Freq; public int a,b,c,d,e,f,g,h; }
 [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern bool EnumDisplayDevices(string d, int i, ref DD dd, int f);
 [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern bool EnumDisplaySettings(string d, int m, ref DM dm);
 [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern int ChangeDisplaySettingsEx(string d, ref DM dm, IntPtr h, int f, IntPtr p);
 public static string Max() {
  string r = "";
  for (int i = 0; ; i++) {
   DD dd = new DD(); dd.cb = Marshal.SizeOf(dd);
   if (!EnumDisplayDevices(null, i, ref dd, 0)) break;
   if ((dd.Flags & 1) == 0) continue;
   DM cur = new DM(); cur.Size = (short)Marshal.SizeOf(cur);
   if (!EnumDisplaySettings(dd.Name, -1, ref cur)) continue;
   int best = cur.Freq; DM pick = cur;
   for (int m = 0; ; m++) { DM x = new DM(); x.Size = (short)Marshal.SizeOf(x); if (!EnumDisplaySettings(dd.Name, m, ref x)) break; if (x.W == cur.W && x.H == cur.H && x.Bpp == cur.Bpp && x.Freq > best) { best = x.Freq; pick = x; } }
   int rc = 0;
   if (best > cur.Freq) { pick.Fields = 0x400000; rc = ChangeDisplaySettingsEx(dd.Name, ref pick, IntPtr.Zero, 1, IntPtr.Zero); }
   r += dd.Name + " " + cur.W + "x" + cur.H + " " + cur.Freq + "->" + best + " rc " + rc + "; ";
  }
  return r;
 }
}
'@
 "refresh " + [Hz]::Max() | Add-Content $l
} catch { "desktop: $($_.Exception.Message)" | Add-Content $l }
Set-Content "$st\prep.done" (Get-Date)
Pump 2000
shutdown /r /t 3
