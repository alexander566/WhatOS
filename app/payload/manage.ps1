param([string]$Action = 'status', [string]$Id = '', [string]$Manifest = '', [string]$Name = '')
$ErrorActionPreference = 'Continue'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$dir = 'C:\ProgramData\WhatOS'
New-Item -ItemType Directory $dir -Force | Out-Null
$sf = "$dir\state.json"
$b = Join-Path $PSScriptRoot 'tweaks.json'; $i = "$dir\tweaks.json"
if ($Manifest -and (Test-Path $b) -and [int](Get-Content $b -Raw | ConvertFrom-Json).version -gt [int](Get-Content $Manifest -Raw | ConvertFrom-Json).version) { $Manifest = $b }
$mf = if ($Manifest) { $Manifest } else {
    if ((Test-Path $i) -and (-not (Test-Path $b) -or [int](Get-Content $i -Raw | ConvertFrom-Json).version -gt [int](Get-Content $b -Raw | ConvertFrom-Json).version)) { $i } else { $b }
}
$M = Get-Content $mf -Raw | ConvertFrom-Json
$hpScheme = '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c'
$whatScheme = '57484154-4f53-4000-8000-506f77657231'
$balanced = '381b4222-f694-41f0-9685-ff5bb260df2e'
$pw = @(
    @('54533251-82be-4824-96c1-47b60b740d00', '7b224883-b3cc-4d79-819f-8374152cbe7c', 90),
    @('48672f38-7a9a-4bb2-8bf8-3d85be19de4e', '2bfc24f9-5ea2-4801-8213-3dbae01aa39d', 6),
    @('54533251-82be-4824-96c1-47b60b740d00', '6c2993b0-8f48-481f-bcc6-00dd2742aa06', 0),
    @('54533251-82be-4824-96c1-47b60b740d00', '4e4450b3-6179-4e91-b8f1-5bb9938f81a1', 0),
    @('54533251-82be-4824-96c1-47b60b740d00', '36687f9e-e3a5-4dbf-b1dc-15eb381c6863', 0),
    @('54533251-82be-4824-96c1-47b60b740d00', '36687f9e-e3a5-4dbf-b1dc-15eb381c6864', 0),
    @('7516b95f-f776-4464-8c53-06167f40cc99', 'aded5e82-b909-4619-9949-f5d71dac0bcb', 0),
    @('7516b95f-f776-4464-8c53-06167f40cc99', 'f1fbfde2-a960-4165-9f88-50667911ce96', 0))

$classic = 'HKCU:\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32'
$ramMenu = 'Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Classes\DesktopBackground\Shell\WhatOSClearRAM'
$deskMenu = 'Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Classes\DesktopBackground\Shell\WhatOS'
$app = 'C:\Program Files\WhatOS\WhatOS.exe'
function Verb($k, $t, $icon, $cmd) {
    New-Item $k -Force | Out-Null; Set-ItemProperty $k MUIVerb $t; if ($icon) { Set-ItemProperty $k Icon $icon }
    if ($cmd) { New-Item "$k\command" -Force | Out-Null; Set-ItemProperty "$k\command" '(default)' $cmd } else { Set-ItemProperty $k SubCommands '' }
}
function Build-Menu {
    Remove-Item $deskMenu -Recurse -Force -EA 0
    Verb $deskMenu 'WhatOS' "$app,0"
    Verb "$deskMenu\shell\1open" 'Open WhatOS' "$app,0" "`"$app`""
    $gm = 'C:\Program Files\WhatOS\WhatOSGame.exe'
    if (Test-Path $gm) {
        Verb "$deskMenu\shell\2game" 'Game Mode' "$gm,0"
        Verb "$deskMenu\shell\2game\shell\1on" 'Turn on' $null "`"$gm`" --on"
        Verb "$deskMenu\shell\2game\shell\2off" 'Turn off' $null "`"$gm`" --off"
        Remove-Item 'Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Classes\DesktopBackground\Shell\WhatOSGameMode' -Recurse -Force -EA 0
    } else { Verb "$deskMenu\shell\2game" 'Set up Game Mode' "$app,0" "`"$app`" --game" }
    Verb "$deskMenu\shell\3power" 'Power plan' 'powercpl.dll,0'
    $n = 0; $l = powercfg /list | Out-String
    foreach ($p in @($whatScheme, 'WhatOS'), @($hpScheme, 'High performance'), @($balanced, 'Balanced')) { if ($l -match $p[0]) { $n++; Verb "$deskMenu\shell\3power\shell\$n" $p[1] $null "conhost.exe --headless powercfg.exe /setactive $($p[0])" } }
}
$ifk = 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces'
function NicKeys { @(Get-ChildItem $ifk -EA 0 | ? { $p = Get-ItemProperty $_.PSPath -EA 0; $p.DhcpIPAddress -or ($p.IPAddress -and "$($p.IPAddress)".Trim()) }) }
function HasPlan { [bool]((powercfg /list | Out-String) -match $whatScheme) }
function RegPath($r) { 'Registry::' + ($r -replace '^HKLM\\', 'HKEY_LOCAL_MACHINE\' -replace '^HKCU\\', 'HKEY_CURRENT_USER\') }
function Norm($v) { if ($null -eq $v) { return $null }; if ($v -is [int] -or $v -is [long] -or $v -is [uint32]) { $x = [long]$v; if ($x -lt 0) { $x += 4294967296 }; return [string]$x }; [string]$v }
$runOk = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run'
$odPol = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\OneDrive'
function Data-Tasks($o) {
    if (-not $script:sched) { $script:sched = New-Object -ComObject Schedule.Service; $script:sched.Connect() }
    foreach ($p in $o.tasks) { $i = $p.LastIndexOf('\'); try { $script:sched.GetFolder('\Microsoft\Windows\' + $p.Substring(0, $i)).GetTask($p.Substring($i + 1)) } catch {} }
}
function Hags-Live {
    if ($null -ne $script:hagsLive) { return $script:hagsLive }
    $script:hagsLive = $false
    try {
        Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices;
public static class WhatHags {
    [StructLayout(LayoutKind.Sequential)] struct A { public uint h; public uint lo; public int hi; public uint n; public uint m; }
    [StructLayout(LayoutKind.Sequential)] struct E { public uint n; public IntPtr p; }
    [StructLayout(LayoutKind.Sequential)] struct Q { public uint h; public uint t; public IntPtr p; public uint s; }
    [DllImport("gdi32.dll")] static extern int D3DKMTEnumAdapters2(ref E e);
    [DllImport("gdi32.dll")] static extern int D3DKMTQueryAdapterInfo(ref Q q);
    [DllImport("gdi32.dll")] static extern int D3DKMTCloseAdapter(ref uint h);
    public static bool On() {
        var e = new E(); if (D3DKMTEnumAdapters2(ref e) != 0 || e.n == 0) return false;
        int z = Marshal.SizeOf(typeof(A)); bool r = false; e.p = Marshal.AllocHGlobal((int)(z * e.n)); IntPtr b = Marshal.AllocHGlobal(4);
        if (D3DKMTEnumAdapters2(ref e) == 0) for (int i = 0; i < e.n; i++) {
            var a = (A)Marshal.PtrToStructure(IntPtr.Add(e.p, i * z), typeof(A)); Marshal.WriteInt32(b, 0);
            var q = new Q { h = a.h, t = 70, p = b, s = 4 };
            if (D3DKMTQueryAdapterInfo(ref q) == 0 && (Marshal.ReadInt32(b) & 3) == 3) r = true;
            D3DKMTCloseAdapter(ref a.h);
        }
        Marshal.FreeHGlobal(b); Marshal.FreeHGlobal(e.p); return r;
    }
}
'@
        $script:hagsLive = [WhatHags]::On()
    } catch {}
    $script:hagsLive
}
function Parts($v) { @("$v" -split ';' | % { $_.Trim() } | ? { $_ }) }
function Eff($o) {
    $c = Get-Op $o
    if ($null -ne $c -or -not $o.r) { return $c }
    if ($o.def -eq 'hags') { return $(if (Hags-Live) { '2' } else { '1' }) }
    if ($null -ne $o.def) { return (Norm $o.def) }
    if ($o.PSObject.Properties.Name -contains 'd') { return (Norm $o.d) }
    $null
}
function Get-Op($o) {
    if ($o.r) {
        $v = $null; try { $v = Get-ItemPropertyValue (RegPath $o.r) $o.n -EA Stop } catch {}
        if ($o.merge) {
            $have = Parts $v
            if (@(Parts $o.v | ? { $_.Split('=')[0] -ne $o.merge -and $have -notcontains $_ }).Count) { return $null }
            return $o.v
        }
        return (Norm $v)
    }
    if ($o.s) { $k = "HKLM:\SYSTEM\CurrentControlSet\Services\$($o.s)"; if (-not (Test-Path $k)) { return 'n/a' }; return (Norm (Get-ItemPropertyValue $k Start -EA 0)) }
    switch ($o.ps) {
        'power' { if ((powercfg /getactivescheme) -match $whatScheme) { 'on' } else { 'off' } }
        'dyntick' { if ((bcdedit /enum '{current}' | Out-String) -match 'disabledynamictick\s+Yes') { 'on' } else { 'off' } }
        'hiber' { if ((Get-ItemPropertyValue HKLM:\SYSTEM\CurrentControlSet\Control\Power HibernateEnabled -EA 0) -eq 0) { 'on' } else { 'off' } }
        'reserved' { if ((Get-ItemPropertyValue HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\ReserveManager ShippedWithReserves -EA 0) -eq 0) { 'on' } else { 'off' } }
        'classic' { if (Test-Path $classic) { 'on' } else { 'off' } }
        'clearram' { if (-not (Test-Path 'C:\Program Files\WhatOS\WhatOSRam.exe')) { 'n/a' } elseif (Test-Path $ramMenu) { 'on' } else { 'off' } }
        'deskmenu' { if (-not (Test-Path $app)) { 'n/a' } elseif (Test-Path $deskMenu) { 'on' } else { 'off' } }
        'memcomp' { if ((Get-MMAgent).MemoryCompression) { 'off' } else { 'on' } }
        'nagle' { $k = NicKeys; if (-not $k) { 'n/a' } elseif (@($k | ? { (Get-ItemProperty $_.PSPath -EA 0).TcpAckFrequency -ne 1 }).Count -eq 0) { 'on' } else { 'off' } }
        'onedrive' {
            if ((Get-ItemProperty $odPol -EA 0).DisableFileSyncNGSC -eq 1) { 'on' }
            elseif (@("$env:LOCALAPPDATA\Microsoft\OneDrive\OneDrive.exe", "$env:ProgramFiles\Microsoft OneDrive\OneDrive.exe", "${env:ProgramFiles(x86)}\Microsoft OneDrive\OneDrive.exe" | ? { Test-Path $_ }).Count) { 'n/a' } else { 'off' }
        }
        'anim' { $m = (Get-ItemProperty 'HKCU:\Control Panel\Desktop' -EA 0).UserPreferencesMask; if (-not $m -or $m.Count -lt 5) { 'n/a' } elseif ($m[4] -band 2) { 'off' } else { 'on' } }
        'datatasks' { $t = Data-Tasks $o; if (-not $t) { 'n/a' } elseif (@($t | ? { $_.Enabled }).Count) { 'off' } else { 'on' } }
        default { 'n/a' }
    }
}
function Target($o, $on) {
    if ($o.ps) { return $(if ($on) { 'on' } else { 'off' }) }
    if ($on) { return (Norm $o.v) }
    if ($o.PSObject.Properties.Name -contains 'd') { return (Norm $o.d) }
    $null
}
function Set-Op($o, $on) {
    if ($o.r) {
        $p = RegPath $o.r
        if ($o.merge) {
            $have = @(Parts (Get-ItemProperty $p -EA 0).($o.n)); $keep = @($have | % { $_.Split('=')[0] }) -contains $o.merge
            $mine = @(Parts $o.v | ? { -not $keep -or $_.Split('=')[0] -ne $o.merge }); $keys = @($mine | % { $_.Split('=')[0] })
            $l = @($have | ? { $keys -notcontains $_.Split('=')[0] }); if ($on) { $l = $mine + $l }
            if (-not $l.Count) { Remove-ItemProperty $p $o.n -EA 0; return }
            if (-not (Test-Path $p)) { New-Item $p -Force | Out-Null }
            New-ItemProperty $p $o.n -PropertyType String -Value (($l -join ';') + ';') -Force | Out-Null
            return
        }
        $want = if ($Action -eq 'restore' -and $null -ne $o.def) { $null } elseif ($on) { $o.v } elseif ($o.PSObject.Properties.Name -contains 'd') { $o.d } else { $null }
        if ($null -eq $want) { Remove-ItemProperty $p $o.n -EA 0; return }
        if (-not (Test-Path $p)) { New-Item $p -Force | Out-Null }
        $t = if ($o.t) { $o.t } else { 'DWord' }
        if ($t -eq 'DWord') { $x = [long]$want; if ($x -gt 2147483647) { $x -= 4294967296 }; $want = [int]$x }
        New-ItemProperty $p $o.n -PropertyType $t -Value $want -Force | Out-Null
        return
    }
    if ($o.s) {
        if (-not (Test-Path "HKLM:\SYSTEM\CurrentControlSet\Services\$($o.s)")) { return }
        $v = if ($on) { $o.v } else { $o.d }
        $m = @{ 2 = 'auto'; 3 = 'demand'; 4 = 'disabled' }[[int]$v]
        sc.exe config $o.s start= $m | Out-Null
        if ($LASTEXITCODE) { Set-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Services\$($o.s)" Start ([int]$v) -EA 0 }
        if ($on -and $v -eq 4) { Stop-Service $o.s -Force -EA 0 }
        return
    }
    switch ($o.ps) {
        'power' {
            if ($on) {
                if (-not (HasPlan)) { powercfg /duplicatescheme $hpScheme $whatScheme 2>&1 | Out-Null }
                $ps = if (HasPlan) { $whatScheme } else { $hpScheme }
                if ($ps -eq $whatScheme) { powercfg /changename $ps 'WhatOS' 'Tuned by WhatOS for games' | Out-Null }
                foreach ($s in $pw) { powercfg /setacvalueindex $ps $s[0] $s[1] $s[2] | Out-Null }
                powercfg /setactive $ps | Out-Null
            } else { if ((powercfg /getactivescheme) -match "$whatScheme|$hpScheme") { powercfg /setactive $balanced | Out-Null }; if (HasPlan) { powercfg /delete $whatScheme | Out-Null } }
            if (Test-Path $deskMenu) { Build-Menu }
        }
        'dyntick' { if ($on) { bcdedit /set disabledynamictick yes | Out-Null } else { bcdedit /deletevalue disabledynamictick | Out-Null } }
        'hiber' { if ($on) { powercfg /h off } else { powercfg /h on } }
        'reserved' { Set-ItemProperty HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\ReserveManager ShippedWithReserves $(if ($on) { 0 } else { 1 }) -Type DWord -EA 0; Start-Process dism.exe "/Online /Set-ReservedStorageState /State:$(if ($on) { 'Disabled' } else { 'Enabled' })" -WindowStyle Hidden }
        'classic' { if ($on) { New-Item $classic -Force | Out-Null; Set-ItemProperty $classic '(default)' '' } else { Remove-Item (Split-Path $classic) -Recurse -Force -EA 0 } }
        'clearram' { if ($on) { New-Item "$ramMenu\command" -Force | Out-Null; Set-ItemProperty $ramMenu MUIVerb 'Clear RAM'; Set-ItemProperty $ramMenu Icon 'C:\Program Files\WhatOS\WhatOSRam.exe,0'; Set-ItemProperty "$ramMenu\command" '(default)' '"C:\Program Files\WhatOS\WhatOSRam.exe"' } else { Remove-Item $ramMenu -Recurse -Force -EA 0 } }
        'deskmenu' { if ($on) { Build-Menu } else { Remove-Item $deskMenu -Recurse -Force -EA 0 } }
        'anim' {
            if (-not ('WhatAnim' -as [type])) { Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public static class WhatAnim { [DllImport("user32.dll")] static extern bool SystemParametersInfo(uint a, uint b, IntPtr c, uint d); [DllImport("user32.dll")] static extern bool SystemParametersInfo(uint a, uint b, int[] c, uint d); public static void Set(bool e) { foreach (uint a in new uint[] { 0x1043, 0x1003, 0x1005, 0x1007, 0x1015, 0x1017 }) SystemParametersInfo(a, 0, (IntPtr)(e ? 1 : 0), 3); SystemParametersInfo(0x49, 8, new[] { 8, e ? 1 : 0 }, 3); } }' }
            [WhatAnim]::Set(-not $on)
            $dk = 'HKCU:\Control Panel\Desktop'; $m = [byte[]](Get-ItemProperty $dk -EA 0).UserPreferencesMask
            if ($m -and $m.Count -ge 5 -and [bool]($m[4] -band 2) -eq [bool]$on) { $m[4] = $m[4] -bxor 2; Set-ItemProperty $dk UserPreferencesMask $m -Type Binary }
        }
        'onedrive' {
            if (-not $on) { Remove-ItemProperty $odPol DisableFileSyncNGSC -EA 0; return }
            if ((Get-Op $o) -eq 'n/a') { return }
            if (-not (Test-Path $odPol)) { New-Item $odPol -Force | Out-Null }
            Set-ItemProperty $odPol DisableFileSyncNGSC 1 -Type DWord
            reg.exe delete 'HKCU\Software\Microsoft\Windows\CurrentVersion\Run' /v OneDriveSetup /f 2>&1 | Out-Null
            reg.exe load HKLM\WhatDef C:\Users\Default\NTUSER.DAT 2>&1 | Out-Null
            if ($LASTEXITCODE -eq 0) { reg.exe delete 'HKLM\WhatDef\Software\Microsoft\Windows\CurrentVersion\Run' /v OneDriveSetup /f 2>&1 | Out-Null; reg.exe unload HKLM\WhatDef 2>&1 | Out-Null }
            foreach ($f in "$env:windir\System32\OneDriveSetup.exe", "$env:windir\SysWOW64\OneDriveSetup.exe") { if (Test-Path $f) { takeown.exe /f $f /a 2>&1 | Out-Null; icacls.exe $f /grant '*S-1-5-32-544:F' 2>&1 | Out-Null; Remove-Item $f -Force -EA 0 } }
        }
        'datatasks' { foreach ($t in Data-Tasks $o) { try { $t.Enabled = -not $on } catch {} } }
        'memcomp' { if ($on) { Disable-MMAgent -MemoryCompression -EA 0 } else { Enable-MMAgent -MemoryCompression -EA 0 } }
        'nagle' { foreach ($k in NicKeys) { if ($on) { Set-ItemProperty $k.PSPath TcpAckFrequency 1 -Type DWord; Set-ItemProperty $k.PSPath TCPNoDelay 1 -Type DWord } else { Remove-ItemProperty $k.PSPath TcpAckFrequency, TCPNoDelay -EA 0 } } }
    }
}
function GState($g) {
    $on = 0; $off = 0; $n = 0
    foreach ($o in $g.ops) {
        $c = Eff $o
        if ($c -eq 'n/a') { continue }
        $n++
        if ($c -eq (Target $o $true)) { $on++ } elseif ($c -eq (Target $o $false)) { $off++ }
    }
    if ($n -eq 0) { 'n/a' } elseif ($on -eq $n) { 'on' } elseif ($off -eq $n) { 'off' } else { 'mixed' }
}
function Load {
    if (Test-Path $sf) { $s = Get-Content $sf -Raw | ConvertFrom-Json } else { $s = $null }
    if (-not $s) {
        $s = [pscustomobject]@{ version = 0; applied = @(); off = @(); history = @() }
        if (Test-Path C:\Windows\WhatOS) { $s.applied = @($M.groups | ? { (GState $_) -eq 'on' } | % id); $s.version = $M.version }
        Save $s
    }
    if (-not ($s.PSObject.Properties.Name -contains 'off')) { $s | Add-Member off @() }
    $s.applied = @($s.applied); $s.off = @($s.off); $s.history = @($s.history)
    $s
}
function Save($s) { $s | ConvertTo-Json -Depth 6 | Set-Content $sf -Encoding UTF8 }
function Snap($g) { @($g.ops | % { Get-Op $_ }) }
function Log($s, $a, $g, $before) { $s.history = @([pscustomobject]@{ t = (Get-Date).ToString('yyyy-MM-dd HH:mm'); a = $a; id = $g.id; name = $g.name; before = $before }) + @($s.history) | select -First 100 }
function Do-Set($s, $g, $on, $why) {
    $before = Snap $g
    foreach ($o in $g.ops) { Set-Op $o $on }
    if ($on) { $s.applied = @(@($s.applied) + $g.id | select -Unique); $s.off = @($s.off | ? { $_ -ne $g.id }) } else { $s.applied = @($s.applied | ? { $_ -ne $g.id }); if ($why -in 'off', 'setup', 'file', 'restore') { $s.off = @(@($s.off) + $g.id | select -Unique) } }
    Log $s $why $g $before
}
function Status($s) {
    $list = foreach ($g in $M.groups) {
        $st = GState $g
        $mine = $s.applied -contains $g.id
        if ($mine -and $st -ne 'on' -and $st -ne 'n/a') { $st = 'yours' }
        [pscustomobject]@{ id = $g.id; name = $g.name; desc = $g.desc; cat = $g.cat; page = $g.page; level = $g.level; rec = [bool]$g.rec; expert = [bool]$g.expert; mineoff = [bool]($s.off -contains $g.id); state = $st }
    }
    [pscustomobject]@{ version = $s.version; manifest = $M.version; groups = @($list); failed = @($s.failed | ? { $_ }); history = @($s.history | select -First 30 | select t, a, id, name); result = (Read-Result) }
}

function Parse-Set($txt) {
    $T = [ordered]@{}
    foreach ($x in ($txt -split ',')) { $k, $v = $x -split ':'; if ($v -in '0', '1' -and @($M.groups | ? id -eq $k).Count) { $T[$k] = $v -eq '1' } }
    $T
}
function Run-Set($s, $T, $why, $al) {
    $gs = @($M.groups | ? { $T.Contains($_.id) })
    foreach ($pass in 1, 2) {
        foreach ($g in $gs) {
            $st = GState $g; $w = $T[$g.id]
            if ($st -ne $(if ($w) { 'on' } else { 'off' }) -and $st -ne 'n/a') { if ($al) { "  pass $pass $($g.id) was $st" | Add-Content $al }; Do-Set $s $g $w $why | Out-Null }
            elseif ($w) { $s.off = @($s.off | ? { $_ -ne $g.id }); if ($st -eq 'on') { $s.applied = @(@($s.applied) + $g.id | select -Unique) } }
            else { $s.applied = @($s.applied | ? { $_ -ne $g.id }); $s.off = @(@($s.off) + $g.id | select -Unique) }
        }
        Save $s
        Start-Sleep 2
    }
    $bad = @(foreach ($g in $gs) {
        $st = GState $g; $w = $T[$g.id]
        if ($st -ne $(if ($w) { 'on' } else { 'off' }) -and $st -ne 'n/a') {
            $o = @($g.ops | ? { $c = Eff $_; $c -ne 'n/a' -and $c -ne (Target $_ $w) } | % { "$($_.r)$($_.s)$($_.ps) $($_.n) is '$(Get-Op $_)'" }) -join '; '
            if ($al) { "  NOT SET $($g.id): $o" | Add-Content $al }
            [pscustomobject]@{ id = $g.id; why = $o }
        }
    })
    , $bad
}
$rf = "$dir\result.json"
function Read-Result { if (Test-Path $rf) { try { Get-Content $rf -Raw -Encoding UTF8 | ConvertFrom-Json } catch {} } }
function Write-Result($T, $bad, $src, $nm, $done) {
    [pscustomobject]@{ t = (Get-Date).ToString('yyyy-MM-dd HH:mm'); source = $src; name = [string]$nm; done = [bool]$done; on = @($T.GetEnumerator() | ? { $_.Value } | % { $_.Key }); off = @($T.GetEnumerator() | ? { -not $_.Value } | % { $_.Key }); bad = @($bad) } | ConvertTo-Json -Depth 5 | Set-Content $rf -Encoding UTF8
}

$knownPs = 'power', 'dyntick', 'hiber', 'reserved', 'classic', 'clearram', 'deskmenu', 'memcomp', 'nagle', 'anim', 'datatasks', 'onedrive'
function OpKey($o) { $o | select * -ExcludeProperty d, def, merge | ConvertTo-Json -Compress -Depth 4 }
function Changes($s) {
    $of = if (Test-Path $i) { $i } elseif (Test-Path $b) { $b }
    $old = @{}; if ($of) { (Get-Content $of -Raw | ConvertFrom-Json).groups | % { $old[$_.id] = @($_.ops) } }
    foreach ($g in $M.groups) {
        if ($g.expert -or $s.off -contains $g.id) { continue }
        $mine = $s.applied -contains $g.id; $had = $old.ContainsKey($g.id)
        $h = @($s.history | ? id -eq $g.id)[0]
        $dud = $mine -and $h -and $h.a -eq 'update' -and @($g.ops | ? { $_.ps }).Count -and @(@($h.before) | ? { $null -ne $_ -and $_ -ne 'n/a' }).Count -eq 0
        $ops = @($g.ops)
        if ($mine -and -not $dud) {
            if (-not $had) { continue }
            $was = @($old[$g.id] | % { OpKey $_ })
            $ops = @($g.ops | ? { $was -notcontains (OpKey $_) })
        } else {
            if (-not $g.rec -or ($had -and -not $dud -and -not (Test-Path C:\Windows\WhatOS))) { continue }
            $st = GState $g
            if ($st -in 'on', 'n/a' -or ($had -and $st -eq 'mixed' -and @($g.ops | ? { $_.s }).Count)) { continue }
        }
        $ops = @($ops | ? { $c = Eff $_; $c -ne 'n/a' -and $c -ne (Target $_ $true) })
        if ($ops.Count) { [pscustomobject]@{ id = $g.id; name = $g.name; desc = $g.desc; new = -not $mine; ops = $ops } }
    }
}
$S = Load
if ($S.applied -contains 'appstart' -and -not @($M.groups | ? id -eq 'appstart').Count) {
    $h = @($S.history | ? id -eq 'appstart')[0]
    if (-not ($h -and @($h.before)[0] -eq 'on')) { foreach ($n in 'Steam', 'Discord') { $v = (Get-ItemProperty $runOk -EA 0).$n; if ($v -and ($v[0] -band 1)) { Remove-ItemProperty $runOk $n -EA 0 } } }
    $S.applied = @($S.applied | ? { $_ -ne 'appstart' }); Save $S
}
if ($S.applied -contains 'power' -and -not (HasPlan) -and (powercfg /getactivescheme) -match $hpScheme) { Set-Op ([pscustomobject]@{ ps = 'power' }) $true }
switch ($Action) {
    'status' { }
    'menu' { if (Test-Path $deskMenu) { Build-Menu } }
    'apply' { $g = $M.groups | ? id -eq $Id; if ($g) { Do-Set $S $g $true 'on' } }
    'revert' { $g = $M.groups | ? id -eq $Id; if ($g) { Do-Set $S $g $false 'off' } }
    'applyset' { foreach ($i in ($Id -split ',')) { $g = $M.groups | ? id -eq $i; if ($g) { Do-Set $S $g $true 'on' } } }
    'load' { $T = Parse-Set $Id; if ($T.Count) { $bad = Run-Set $S $T 'file'; Write-Result $T $bad 'file' $Name $true } }
    'retry' {
        $R = Read-Result
        if ($R) {
            $T = [ordered]@{}; foreach ($i in $R.on) { $T[$i] = $true }; foreach ($i in $R.off) { $T[$i] = $false }
            $bad = Run-Set $S $T $R.source
            Write-Result $T $bad $R.source $R.name $true
        }
    }
    'firstrun' {
        $pub = 'C:\Users\Public\WhatOS'; $td = "$dir\apply.todo"; $al = "$pub\apply.log"
        New-Item -ItemType Directory $pub -Force | Out-Null
        if ($env:USERNAME -like 'defaultuser*') { "$(Get-Date) skipped for $env:USERNAME" | Add-Content $al; exit }
        $prep = -not (Test-Path C:\Windows\WhatOS\whatos-prep.ps1) -or (Test-Path "$pub\prep.done")
        $try = 1
        if (Test-Path $td) { $try = [int](Get-Content $td -Raw | ConvertFrom-Json).try + 1 }
        "$(Get-Date) run $try as $env:USERNAME, setup screen done $prep" | Add-Content $al
        $pf = 'C:\Windows\WhatOS\settings.json'; $p = $null; $pn = ''
        if (Test-Path $pf) { try { $p = Get-Content $pf -Raw -Encoding UTF8 | ConvertFrom-Json; $pn = [string]$p.name; "  settings file $pn" | Add-Content $al } catch { "  settings file unreadable: $($_.Exception.Message)" | Add-Content $al } }
        $T = [ordered]@{}
        foreach ($g in $M.groups) {
            if ($p -and @($p.on) -contains $g.id) { $T[$g.id] = $true }
            elseif ($p -and @($p.off) -contains $g.id) { $T[$g.id] = $false }
            elseif ($g.rec -and $S.off -notcontains $g.id) { $T[$g.id] = $true }
        }
        $bad = Run-Set $S $T 'setup' $al
        "  $($T.Count - $bad.Count) of $($T.Count) $(if ($p) { 'settings match the file' } else { 'recommended are on' })" | Add-Content $al
        $done = $prep -and (-not $bad.Count -or $try -ge 3)
        Write-Result $T $bad 'setup' $pn $done
        if (-not $prep) { Remove-Item $td -Force -EA 0 }
        elseif (-not $done) { @{ try = $try } | ConvertTo-Json | Set-Content $td }
        else {
            Remove-Item $td -Force -EA 0
            Unregister-ScheduledTask -TaskName WhatOSApply -Confirm:$false -EA 0
            "  finished$(if ($bad.Count) { ', gave up on ' + (@($bad | % id) -join ', ') })" | Add-Content $al
        }
    }
    'undo' {
        $h = @($S.history)[0]
        $g = $M.groups | ? id -eq $h.id
        if ($h -and $g) {
            $ops = @($g.ops)
            for ($i = 0; $i -lt $ops.Count; $i++) {
                $o = $ops[$i]; $b = @($h.before)[$i]
                if ($b -eq 'n/a') { continue }
                if ($o.ps) { Set-Op $o ($b -eq 'on') }
                elseif ($o.merge) { Set-Op $o ($b -eq $o.v) }
                elseif ($b -eq (Target $o $true)) { Set-Op $o $true }
                elseif ($b -eq (Target $o $false)) { Set-Op $o $false }
                elseif ($o.r) { $p = RegPath $o.r; if ($null -eq $b) { Remove-ItemProperty $p $o.n -EA 0 } else { $t = if ($o.t) { $o.t } else { 'DWord' }; $v = if ($t -eq 'DWord') { $x = [long]$b; if ($x -gt 2147483647) { $x -= 4294967296 }; [int]$x } else { $b }; New-ItemProperty $p $o.n -PropertyType $t -Value $v -Force | Out-Null } }
                elseif ($o.s) { Set-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Services\$($o.s)" Start ([int]$b) -EA 0 }
            }
            $x = GState $g; $S.applied = @($S.applied | ? { $_ -ne $g.id }); $S.off = @($S.off | ? { $_ -ne $g.id })
            if ($x -eq 'on') { $S.applied += $g.id } else { $S.off += $g.id }
            $S.history = @($S.history | select -Skip 1)
        }
    }
    'update' {
        $ch = @(Changes $S); $S | Add-Member failed @() -Force
        foreach ($c in $ch) {
            $g = $M.groups | ? id -eq $c.id; $before = Snap $g
            foreach ($pass in 1, 2) { foreach ($o in $c.ops) { if ((Eff $o) -ne (Target $o $true)) { Set-Op $o $true } } }
            if (@($c.ops | ? { (Eff $_) -ne (Target $_ $true) }).Count) { $S.failed += $g.name }
            else { $S.applied = @(@($S.applied) + $g.id | select -Unique) }
            Log $S 'update' $g $before
        }
        $S.version = $M.version
        if ($Manifest) {
            $keep = @($M.groups | ? { -not @($_.ops | ? { $_.ps -and $knownPs -notcontains $_.ps }).Count })
            [pscustomobject]@{ version = $M.version; groups = $keep } | ConvertTo-Json -Depth 8 | Set-Content "$dir\tweaks.json" -Encoding UTF8
        }
    }
    'diff' {
        $ch = @(Changes $S)
        [pscustomobject]@{ version = $M.version; current = $S.version; changes = @($ch | select id, name, desc, new) } | ConvertTo-Json -Depth 4 -Compress
        exit
    }
    'restore' {
        foreach ($g in $M.groups) { if ((GState $g) -ne 'off' -or @($g.ops | ? { $null -ne $_.def }).Count) { Do-Set $S $g $false 'restore' } }
        $S.applied = @()
        Remove-Item $rf -Force -EA 0
        Set-Content "$dir\noupdatecheck" 1
        $bk = Get-Item 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Shell Extensions\Blocked' -EA 0
        if ($bk) { foreach ($v in $bk.Property) { if ([string]$bk.GetValue($v) -like 'WhatOS:*') { Remove-ItemProperty -LiteralPath $bk.PSPath -Name $v -EA 0 } } }
        foreach ($h in 'HKEY_LOCAL_MACHINE', 'HKEY_CURRENT_USER') { foreach ($c in '*', 'AllFilesystemObjects', 'Directory', 'Folder', 'Directory\Background', 'DesktopBackground', 'Drive') {
            Get-ChildItem -LiteralPath "Registry::$h\SOFTWARE\Classes\$c\shell" -EA 0 | ? { $_.GetValue('LegacyDisable') -eq 'WhatOS' } | % { Remove-ItemProperty -LiteralPath $_.PSPath -Name LegacyDisable -EA 0 }
        } }
        Unregister-ScheduledTask -TaskName WhatOSUpdateCheck, WhatOSClean -Confirm:$false -EA 0
    }
}
Save $S
Status $S | ConvertTo-Json -Depth 5 -Compress
