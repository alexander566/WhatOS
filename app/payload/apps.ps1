param([string]$Mode = 'admin')
if ($env:USERNAME -like 'defaultuser*') { exit }
$d = 'C:\Users\Public\WhatOS'
New-Item -ItemType Directory $d -Force | Out-Null
$log = "$d\apps-$Mode.log"
function W($m) { "$(Get-Date -f HH:mm:ss) $m" | Add-Content $log }
function St($m) { Set-Content "$d\apps.status" $m }
W "start as $(whoami)"
St 'Waiting for the internet'
for ($n = 0; $n -lt 43200; $n++) { try { $tc = New-Object Net.Sockets.TcpClient; $tc.Connect('1.1.1.1', 443); $tc.Close(); break } catch { Start-Sleep 2 } }
W 'online'
$list = @(Get-Content C:\Windows\WhatOS\apps.txt -EA 0 | ? { $_ -match "\|$Mode\|" })
if ($Mode -eq 'admin') {
    $list += 'Microsoft.VCRedist.2015+.x64|admin|Visual C++ x64', 'Microsoft.VCRedist.2015+.x86|admin|Visual C++ x86'
}
$wg = $null
$direct = @($list | ? { $_ -match '^https?://' })
$list = @($list | ? { $_ -notmatch '^https?://' })
$i = 0
foreach ($l in $direct) {
    $i++
    $url, $m, $name, $args2 = $l -split '\|'
    St "Installing $name ($i of $($direct.Count))"
    try {
        $f = "$env:TEMP\whatos-$i.exe"
        if ($args2 -like 'RUNONCE*') {
            $f = "C:\Users\Public\WhatOS\$($name -replace '[^A-Za-z0-9]','')-setup.exe"
            (New-Object Net.WebClient).DownloadFile($url, $f)
            New-Item 'HKCU:\Software\Microsoft\Windows\CurrentVersion\RunOnce' -Force | Out-Null
            Set-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\RunOnce' "WhatOS$($name -replace '[^A-Za-z0-9]','')" ("`"$f`" " + ($args2 -replace '^RUNONCE\s*','')).Trim()
            W "$name installer opens at next sign-in"
            continue
        }
        (New-Object Net.WebClient).DownloadFile($url, $f)
        $p = Start-Process $f -ArgumentList $args2 -PassThru
        $null = $p.Handle
        $done = @{ 'Discord' = "$env:LOCALAPPDATA\Discord\app-*\Discord.exe" }[$name]
        for ($w = 0; $w -lt 84 -and -not $p.HasExited; $w++) { if ($done -and (Test-Path $done) -and (Test-Path ($sq = Join-Path (Split-Path (Split-Path $done)) 'SquirrelSetup.log')) -and (Select-String -Path $sq -Pattern 'Updating shortcut' -Quiet)) { Start-Sleep 5; break }; Start-Sleep 5 }
        if ($name -eq 'Discord' -and ($fr = Get-ChildItem $done -EA 0 | sort FullName -Descending | select -First 1)) { Start-Sleep 5; Get-Process Discord -EA 0 | Stop-Process -Force -EA 0; Start-Sleep 2; Start-Process $fr.FullName '--squirrel-firstrun'; Start-Sleep 45; W "Discord first run done" }
        if (-not $p.HasExited -and $done -and (Test-Path $done)) { W "$name (direct) installed after $($w*5) s" }
        elseif (-not $p.WaitForExit(1000)) { $p | Stop-Process -Force -EA 0; Get-Process | ? { $_.Path -like "$env:TEMP\whatos-*" } | Stop-Process -Force -EA 0; W "$name timed out" } else { W "$name (direct) exit $($p.ExitCode)" }
    } catch { W "$name direct failed: $($_.Exception.Message)" }
}
for ($k = 0; $k -lt 120 -and -not $wg -and $list.Count; $k++) {
    $c = @((Get-Command winget.exe -EA 0).Source) + @(Get-ChildItem "$env:ProgramFiles\WindowsApps\Microsoft.DesktopAppInstaller_*_x64__8wekyb3d8bbwe\winget.exe" -EA 0 | sort FullName -Descending | % FullName)
    foreach ($x in $c) { if ($x) { & $x --version 2>&1 | Out-Null; if ($LASTEXITCODE -eq 0) { $wg = $x; break } } }
    if ($wg) { break }
    if ($k -eq 0 -or $k % 12 -eq 0) { try { Add-AppxPackage -RegisterByFamilyName -MainPackage Microsoft.DesktopAppInstaller_8wekyb3d8bbwe -EA Stop } catch { W "register: $($_.Exception.Message)" } }
    if ($k -eq 12) {
        try {
            $t = "$env:TEMP\whatos-wg"; New-Item -ItemType Directory $t -Force | Out-Null
            $wc = New-Object Net.WebClient
            $wc.DownloadFile('https://github.com/microsoft/winget-cli/releases/latest/download/DesktopAppInstaller_Dependencies.zip', "$t\dep.zip")
            $wc.DownloadFile('https://aka.ms/getwinget', "$t\wg.msixbundle")
            Expand-Archive "$t\dep.zip" "$t\dep" -Force
            Get-ChildItem "$t\dep" -Recurse -Filter *.appx | ? { $_.FullName -match 'x64' } | % { try { Add-AppxPackage $_.FullName -EA Stop } catch { W "dep $($_.Exception.Message)" } }
            Add-AppxPackage "$t\wg.msixbundle" -EA Stop
            W 'winget installed from GitHub'
        } catch { W "winget download: $($_.Exception.Message)" }
    }
    St 'Getting the app installer ready'
    Start-Sleep 5
}
W "winget $wg"
$fb = @{
    'Google.Chrome' = 'https://dl.google.com/chrome/install/latest/chrome_installer.exe|/silent /install'
    'Mozilla.Firefox' = 'https://download.mozilla.org/?product=firefox-latest-ssl&os=win64&lang=en-US|/S'
    'Brave.Brave' = 'https://laptop-updates.brave.com/latest/winx64|--install --silent --system-level'
    'Valve.Steam' = 'https://cdn.akamai.steamstatic.com/client/installer/SteamSetup.exe|/S'
    'EpicGames.EpicGamesLauncher' = 'https://launcher-public-service-prod06.ol.epicgames.com/launcher/api/installer/download/EpicGamesLauncherInstaller.msi|msi'
    'Telegram.TelegramDesktop' = 'https://telegram.org/dl/desktop/win64|/VERYSILENT /NORESTART'
    'Opera.OperaGX' = 'https://net.geo.opera.com/opera_gx/stable/windows|/silent /allusers=1 /launchbrowser=0'
}
function Direct($url, $a, $name) {
    try {
        $f = "$env:TEMP\whatos-fb-$($name -replace '[^A-Za-z0-9]','').$(if ($a -eq 'msi') { 'msi' } else { 'exe' })"
        (New-Object Net.WebClient).DownloadFile($url, $f)
        $p = if ($a -eq 'msi') { Start-Process msiexec.exe "/i `"$f`" /qn /norestart" -PassThru } else { Start-Process $f -ArgumentList $a -PassThru }
        $null = $p.Handle
        if (-not $p.WaitForExit(900000)) { $p | Stop-Process -Force -EA 0; W "$name direct timed out"; return }
        W "$name direct exit $($p.ExitCode)"
    } catch { W "$name direct failed: $($_.Exception.Message)" }
}
if ($wg -and $list.Count) {
    & $wg source update 2>&1 | Out-Null
    if ($list -match '^[0-9A-Z]{12}\|') { & $wg settings --enable BypassCertificatePinningForMicrosoftStore 2>&1 | Out-Null; W 'store pinning bypass on' }
    $q = New-Object System.Collections.Queue
    for ($i = 0; $i -lt $list.Count; $i++) { $q.Enqueue(@{ l = $list[$i]; n = $i + 1; t = 0 }) }
    $run = @(); $fail = @(); $ok = 0
    while ($q.Count -or $run.Count) {
        while ($q.Count -and $run.Count -lt 3) {
            $j = $q.Dequeue(); $j.t++
            $id, $m, $name = $j.l -split '\|'
            $src = if ($id -match '^[0-9A-Z]{12}$') { 'msstore' } else { 'winget' }
            $j.o = "$d\wg-$($j.n).txt"; $j.name = $name; $j.id = $id; $j.s = Get-Date
            $j.p = Start-Process $wg -ArgumentList "install --id $id -e --source $src --silent --accept-package-agreements --accept-source-agreements --disable-interactivity" -PassThru -WindowStyle Hidden -RedirectStandardOutput $j.o
            $null = $j.p.Handle
            $run += $j
        }
        St ("Installing " + (($run | % { $_.name }) -join ', ') + " ($ok of $($list.Count) done)")
        Start-Sleep 2
        foreach ($j in @($run)) {
            if (-not $j.p.HasExited) {
                if (((Get-Date) - $j.s).TotalMinutes -gt 15) { $j.p | Stop-Process -Force -EA 0; W "$($j.name) ($($j.id)) timed out after 15 min"; $run = @($run | ? { $_ -ne $j }); $fail += $j }
                continue
            }
            $run = @($run | ? { $_ -ne $j })
            $ec = $j.p.ExitCode
            W "$($j.name) ($($j.id)) exit $ec after $([int]((Get-Date) - $j.s).TotalSeconds) s"
            if (-not $ec) { $ok++; continue }
            $busy = $ec -eq -1978335216 -or $ec -eq -2147023278 -or $ec -eq 1618 -or (Select-String -Path $j.o -Pattern 'another install|1618|in progress' -Quiet -EA 0)
            if ($busy -and $j.t -lt 6) { W "$($j.name) busy, queued again"; $q.Enqueue($j); continue }
            W ((Get-Content $j.o -EA 0 | ? { $_.Trim() } | select -Last 3) -join ' | ')
            $fail += $j
        }
    }
    if ($fail.Count) {
        & $wg source reset --force 2>&1 | Out-Null; & $wg source update 2>&1 | Out-Null; W 'source reset, retry failed one by one'
        foreach ($j in $fail) {
            St "Installing $($j.name) again"
            $src = if ($j.id -match '^[0-9A-Z]{12}$') { 'msstore' } else { 'winget' }
            $p = Start-Process $wg -ArgumentList "install --id $($j.id) -e --source $src --silent --accept-package-agreements --accept-source-agreements --disable-interactivity" -PassThru -WindowStyle Hidden -RedirectStandardOutput $j.o
            $null = $p.Handle
            if (-not $p.WaitForExit(900000)) { $p | Stop-Process -Force -EA 0; W "$($j.name) retry timed out"; continue }
            W "$($j.name) ($($j.id)) retry exit $($p.ExitCode)"
            if ($p.ExitCode -and $fb[$j.id]) { $u, $a = $fb[$j.id] -split '\|', 2; St "Installing $($j.name) from its own site"; Direct $u $a $j.name }
        }
    }
} elseif ($list.Count) { W 'winget not available, apps skipped' }
$arp = @(Get-ItemProperty HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*, HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*, HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\* -EA 0 | % { $_.DisplayName } | ? { $_ })
$miss = @()
foreach ($l in @(Get-Content C:\Windows\WhatOS\apps.txt -EA 0 | ? { $_ -match "\|$Mode\|" })) {
    $f = $l -split '\|'
    if ($f[0] -match '^https?://') { $id = $null; $name = $f[2] } else { $id = $f[0]; $name = $f[2] }
    $have = $false
    if ($id -and $wg) { & $wg list --id $id -e --accept-source-agreements 2>&1 | Out-Null; $have = -not $LASTEXITCODE }
    if (-not $have) { $have = [bool]($arp -match ('\b' + [regex]::Escape($name) + '\b')) }
    if (-not $have -and $name -eq 'Xbox') { $have = [bool](Get-AppxPackage Microsoft.GamingApp -EA 0) }
    if (-not $have) { $miss += $name }
}
W "missing: $($miss -join ', ')"
if ($miss.Count) { Add-Content "$d\apps.failed" $miss } 
if ($Mode -eq 'admin') {
    try {
        $v = Get-CimInstance Win32_VideoController | ? { $_.PNPDeviceID -match 'VEN_10DE' } | select -First 1
        if ($v) {
            St 'Checking the NVIDIA driver'
            $want = $v.Name -replace '^NVIDIA ', ''
            $x = [xml](Invoke-WebRequest 'https://www.nvidia.com/Download/API/lookupValueSearch.aspx?TypeID=3' -UseBasicParsing -UserAgent 'Mozilla/5.0' -TimeoutSec 60).Content
            $lap = [bool](Get-CimInstance Win32_Battery -EA 0)
            $got = foreach ($c in @($x.LookupValueSearch.LookupValues.LookupValue | ? { ($_.Name -replace '^NVIDIA ', '') -eq $want })) {
                $r = Invoke-RestMethod "https://gfwsl.geforce.com/services_toolkit/services/com/nvidia/services/AjaxDriverService.php?func=DriverManualLookup&psid=$($c.ParentID)&pfid=$($c.Value)&osID=57&languageCode=1033&isWHQL=1&dch=1&sort1=0&numberOfResults=1" -UserAgent 'Mozilla/5.0' -TimeoutSec 60
                $r.IDS[0].downloadInfo
            }
            $pick = @($got | ? { $_.DownloadURL -match $(if ($lap) { 'notebook' } else { 'desktop' }) }) + @($got) | select -First 1
            $have = (($v.DriverVersion -split '\.')[2..3] -join '') -replace '^.*(\d{5})$', '$1'
            $haveV = [double]($have.Substring(0, 3) + '.' + $have.Substring(3))
            W "nvidia $($v.Name) has $haveV latest $($pick.Version)"
            if ($pick -and [double]$pick.Version -gt $haveV) {
                St "Downloading NVIDIA driver $($pick.Version)"
                $f = "$d\nvidia-$($pick.Version).exe"
                (New-Object Net.WebClient).DownloadFile($pick.DownloadURL, $f)
                St "Installing NVIDIA driver $($pick.Version)"
                $p = Start-Process $f '-s -noreboot -noeula' -PassThru
                if (-not $p.WaitForExit(1800000)) { $p | Stop-Process -Force -EA 0; W 'nvidia driver timed out' } else { W "nvidia driver exit $($p.ExitCode)" }
                Remove-Item $f -Force -EA 0
            }
        }
    } catch { W "nvidia driver: $($_.Exception.Message)" }
    if (Test-Path C:\Windows\WhatOS\keep.ps1) { St 'Adding your kept games'; try { & C:\Windows\WhatOS\keep.ps1 } catch { W "keep: $($_.Exception.Message)" } }
    try {
        $br = @{ 'Chrome' = 'ChromeHTML'; 'Firefox' = 'FirefoxURL-308046B0AF4A39CB'; 'Brave' = 'BraveHTML' }
        $pick = @(Get-Content C:\Windows\WhatOS\apps.txt -EA 0 | % { ($_ -split '\|')[2] } | ? { $br[$_] }) | select -First 1
        $pid2 = if ($pick) { $br[$pick] }
        if ($pid2 -and (Test-Path "Registry::HKEY_CLASSES_ROOT\$pid2")) {
            $hp = if ($pick -eq 'Firefox') { 'FirefoxHTML-308046B0AF4A39CB' } else { $pid2 }
            $rows = foreach ($r in @(@('.htm', $hp), @('.html', $hp), @('http', $pid2), @('https', $pid2))) { '  <Association Identifier="' + $r[0] + '" ProgId="' + $r[1] + '" ApplicationName="' + $pick + '" />' }
            $x = @('<?xml version="1.0" encoding="UTF-8"?>', '<DefaultAssociations>') + $rows + @('</DefaultAssociations>')
            Set-Content C:\Windows\WhatOS\assoc.xml $x -Encoding UTF8
            New-Item HKLM:\SOFTWARE\Policies\Microsoft\Windows\System -Force | Out-Null
            Set-ItemProperty HKLM:\SOFTWARE\Policies\Microsoft\Windows\System DefaultAssociationsConfiguration C:\Windows\WhatOS\assoc.xml
            Set-ItemProperty HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\RunOnce WhatOSAssoc 'reg delete HKLM\SOFTWARE\Policies\Microsoft\Windows\System /v DefaultAssociationsConfiguration /f'
            W "default browser $pick"
        }
    } catch { W "default browser: $($_.Exception.Message)" }
    if (Test-Path 'C:\Program Files\Windows Defender\MpCmdRun.exe') {
        try { Update-MpSignature -EA Stop; W 'defender signatures updated' } catch { W "defender sig: $($_.Exception.Message)" }
        Register-ScheduledTask -TaskName WhatOSDefenderUpdate -Action (New-ScheduledTaskAction -Execute powershell.exe -Argument '-NoProfile -Command Update-MpSignature') -Trigger (New-ScheduledTaskTrigger -Daily -At 13:00) -User 'NT AUTHORITY\SYSTEM' -RunLevel Highest -Settings (New-ScheduledTaskSettingsSet -StartWhenAvailable) -Force | Out-Null
    }
    Set-Content "$d\apps.done" (Get-Date)
    Unregister-ScheduledTask -TaskName WhatOSApps -Confirm:$false -EA 0
} else { Set-Content "$d\apps-user.done" (Get-Date) }
St 'Apps done'
W 'end'
