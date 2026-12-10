$l='C:\Users\Public\WhatOS\desk.log'
try {
 New-Item 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search' -Force -EA 0 | Out-Null
 foreach($n in 'SearchboxTaskbarMode','SearchboxTaskbarModeCache'){ Set-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search' $n 1 -Type DWord }
 for($i=0;$i -lt 30 -and -not (Get-Process explorer -EA 0);$i++){ Start-Sleep 2 }
 Start-Sleep 5
 Stop-Process -Name explorer -Force -EA 0
 Start-Sleep 3
 if(-not (Get-Process explorer -EA 0)){ Start-Process explorer.exe }
 Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices; using System.Reflection;
[ComImport, Guid("6D5140C1-7436-11CE-8034-00AA006009FA"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IServiceProvider2 { [PreserveSig] int QueryService(ref Guid s, ref Guid i, out IntPtr p); }
[ComImport, Guid("000214E2-0000-0000-C000-000000000046"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IShellBrowser { void a1(); void a2(); void a3(); void a4(); void a5(); void a6(); void a7(); void a8(); void a9(); void a10(); void a11(); void a12(); [PreserveSig] int QueryActiveShellView(out IntPtr v); }
[ComImport, Guid("1af3a467-214f-4298-908e-06b03e0b39f9"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IFolderView2 { void b1(); void b2(); void b3(); void b4(); void b5(); void b6(); void b7(); void b8(); void b9(); void b10(); void b11(); void b12(); void b13(); void b14();
 void c1(); void c2(); void c3(); void c4(); void c5(); void c6(); void c7(); void c8(); void c9(); void c10(); void c11(); void c12(); void c13(); void c14(); void c15(); void c16(); void c17(); void c18();
 [PreserveSig] int SetViewModeAndIconSize(int mode, int size); [PreserveSig] int GetViewModeAndIconSize(out int mode, out int size); }
public static class Desk { static void L(string m){}
 public static string Set(int size) {
  Type t = Type.GetTypeFromCLSID(new Guid("9BA05972-F6A8-11CF-A442-00A0C90A8F39"));
  object sw = Activator.CreateInstance(t); L("sw");
  object[] a = { 0, null, 8, 0, 1 };
  ParameterModifier pm = new ParameterModifier(5); pm[3] = true;
  object disp = t.InvokeMember("FindWindowSW", BindingFlags.InvokeMethod, null, sw, a, new ParameterModifier[] { pm }, null, null);
  L("disp " + (disp==null)); IServiceProvider2 sp = (IServiceProvider2)disp; L("sp");
  Guid sid = new Guid("4C96BE40-915C-11CF-99D3-00AA004AE837"), iid = typeof(IShellBrowser).GUID; IntPtr pb;
  int hr = sp.QueryService(ref sid, ref iid, out pb); if (hr != 0) return "qs " + hr;
  L("qs ok"); IShellBrowser b = (IShellBrowser)Marshal.GetObjectForIUnknown(pb); L("b");
  IntPtr pv; hr = b.QueryActiveShellView(out pv); if (hr != 0) return "view " + hr;
  L("view ok"); IFolderView2 fv = (IFolderView2)Marshal.GetObjectForIUnknown(pv); L("fv");
  int m, s; fv.GetViewModeAndIconSize(out m, out s); L("gvm"); string before = m + "/" + s;
  if (size > 0) hr = fv.SetViewModeAndIconSize(1, size);
  fv.GetViewModeAndIconSize(out m, out s);
  return "before " + before + " after " + m + "/" + s + " hr " + hr;
 }
}
'@
 $r=$null
 for($i=0;$i -lt 20;$i++){ Start-Sleep 3; try { $r=[Desk]::Set(32); break } catch { $r="try $i " + $_.Exception.Message } }
 foreach($n in 'SearchboxTaskbarMode','SearchboxTaskbarModeCache'){ Set-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search' $n 1 -Type DWord }
 "$(Get-Date -f HH:mm:ss) search $((Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search').SearchboxTaskbarMode), icons $r" | Add-Content $l
 $br=@{ 'Chrome'=@('ChromeHTML','Google Chrome'); 'Firefox'=@('FirefoxURL-308046B0AF4A39CB','Firefox-308046B0AF4A39CB'); 'Brave'=@('BraveHTML','Brave') }
 $pick=@(Get-Content C:\Windows\WhatOS\apps.txt -EA 0 | % { ($_ -split '\|')[2] } | ? { $br[$_] }) | select -First 1
 if($pick){
  $cur=(Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\Shell\Associations\UrlAssociations\https\UserChoice' -EA 0).ProgId
  if($cur -ne $br[$pick][0]){ Start-Process "ms-settings:defaultapps?registeredAppMachine=$($br[$pick][1])"; "browser $cur -> opened settings for $pick" | Add-Content $l }
 }
} catch { "$(Get-Date -f HH:mm:ss) desk: $($_.Exception.Message)" | Add-Content $l }
