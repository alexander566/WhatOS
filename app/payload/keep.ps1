$d = 'C:\Users\Public\WhatOS'
New-Item -ItemType Directory $d -Force | Out-Null
$log = "$d\keep.log"
function W($m) { "$(Get-Date -f HH:mm:ss) $m" | Add-Content $log }
$src = 'C:\Windows\WhatOS\keep'
$k = Get-Content "$src\keep.json" -Raw | ConvertFrom-Json
W "keep $($k | ConvertTo-Json -Compress -Depth 5)"
$rels = @($k.inplace | ? { $_ })
for ($i = 0; $i -lt $rels.Count; $i++) {
    $from = "C:\WhatOS-Keep\$i"; $to = "C:\$($rels[$i])"
    if (-not (Test-Path $from)) { W "in place missing $from ($to)"; continue }
    New-Item -ItemType Directory (Split-Path $to) -Force | Out-Null
    if (-not (Test-Path $to)) { Move-Item $from $to -Force; W "back $to" }
    elseif ((Get-Item $from).PSIsContainer) { robocopy.exe $from $to /E /MOVE /R:1 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null; W "merged $to" }
    else { Move-Item $from $to -Force; W "replaced $to" }
}
if ($rels.Count -and -not (Get-ChildItem C:\WhatOS-Keep -Force -EA 0)) { Remove-Item C:\WhatOS-Keep -Force -EA 0 }
$libs = @(@($k.steam) | ? { $_ -and (Test-Path "$_\steamapps") })
if ($libs.Count) {
    $sp = (Get-ItemProperty 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam' -EA 0).InstallPath
    if (-not $sp) { $sp = "${env:ProgramFiles(x86)}\Steam" }
    if (Test-Path "$sp\steam.exe") {
        Get-Process steam, steamwebhelper -EA 0 | Stop-Process -Force -EA 0
        Start-Sleep 2
        New-Item -ItemType Directory "$sp\steamapps" -Force | Out-Null
        $vf = "$sp\steamapps\libraryfolders.vdf"
        $paths = @($sp)
        if (Test-Path $vf) { $paths += [regex]::Matches((Get-Content $vf -Raw), '"path"\s+"(.+?)"') | % { $_.Groups[1].Value -replace '\\\\', '\' } }
        $paths += $libs
        $seen = @{}; $paths = @($paths | ? { $_ -and -not $seen[$_.TrimEnd('\').ToLower()] -and ($seen[$_.TrimEnd('\').ToLower()] = 1) } | % { $_.TrimEnd('\') })
        $q = [char]34; $o = New-Object System.Text.StringBuilder
        [void]$o.Append("${q}libraryfolders${q}`n{`n")
        for ($i = 0; $i -lt $paths.Count; $i++) {
            $p = $paths[$i]; $cid = $null
            if (Test-Path "$p\libraryfolder.vdf") { $cid = [regex]::Match((Get-Content "$p\libraryfolder.vdf" -Raw), '"contentid"\s+"(\d+)"').Groups[1].Value }
            if (-not $cid) { $cid = [string](Get-Random -Minimum 1000000000 -Maximum 2147483647) + [string](Get-Random -Minimum 100000000 -Maximum 999999999) }
            if ($i -gt 0 -and -not (Test-Path "$p\libraryfolder.vdf")) { Set-Content "$p\libraryfolder.vdf" "${q}libraryfolder${q}`n{`n`t${q}contentid${q}`t`t${q}$cid${q}`n`t${q}label${q}`t`t${q}${q}`n}`n" -Encoding ascii -NoNewline }
            $e = $p -replace '\\', '\\'
            [void]$o.Append("`t${q}$i${q}`n`t{`n`t`t${q}path${q}`t`t${q}$e${q}`n`t`t${q}label${q}`t`t${q}${q}`n`t`t${q}contentid${q}`t`t${q}$cid${q}`n`t`t${q}totalsize${q}`t`t${q}0${q}`n`t`t${q}update_clean_bytes_tally${q}`t`t${q}0${q}`n`t`t${q}time_last_update_verified${q}`t`t${q}0${q}`n`t`t${q}apps${q}`n`t`t{`n`t`t}`n`t}`n")
        }
        [void]$o.Append("}`n")
        if (Test-Path $vf) { Copy-Item $vf "$vf.whatos-bak" -Force }
        [IO.File]::WriteAllText($vf, $o.ToString())
        W "steam libraries: $($paths -join ', ')"
    } else { W "steam not installed at $sp, libraries not added: $($libs -join ', ')" }
}
if ($k.riot) {
    $to = $k.riot.to; $from = $k.riot.from; $toW = $to -replace '/', '\'
    $rc = "$toW\Riot Client\RiotClientServices.exe"
    if (Test-Path $rc) {
        $pd = "$env:ProgramData\Riot Games"
        if (Test-Path "$src\riot") { robocopy.exe "$src\riot" "$pd" /E /R:1 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null }
        Get-ChildItem $pd -Recurse -File -Include *.yaml, *.json -EA 0 | % {
            $t = [IO.File]::ReadAllText($_.FullName)
            $n = [regex]::Replace($t, [regex]::Escape($from), $to.Replace('$', '$$'), 'IgnoreCase')
            $n = [regex]::Replace($n, [regex]::Escape(($from -replace '/', '\')), $toW.Replace('$', '$$'), 'IgnoreCase')
            if ($n -ne $t) { [IO.File]::WriteAllText($_.FullName, $n) }
        }
        $sm = "$env:ProgramData\Microsoft\Windows\Start Menu\Programs\Riot Games"
        New-Item -ItemType Directory $sm -Force | Out-Null
        $ws = New-Object -ComObject WScript.Shell
        $l = $ws.CreateShortcut("$sm\Riot Client.lnk"); $l.TargetPath = $rc; $l.WorkingDirectory = Split-Path $rc; $l.Save()
        $names = @{ valorant = 'VALORANT'; league_of_legends = 'League of Legends'; teamfighttactics = 'Teamfight Tactics' }
        foreach ($g in @($k.riot.games)) {
            $nm = $names[$g]; if (-not $nm) { continue }
            foreach ($f in "$sm\$nm.lnk", "$env:PUBLIC\Desktop\$nm.lnk") {
                $l = $ws.CreateShortcut($f); $l.TargetPath = $rc; $l.Arguments = "--launch-product=$g --launch-patchline=live"; $l.WorkingDirectory = Split-Path $rc; $l.Save()
            }
        }
        W "riot restored to ${toW}: $(@($k.riot.games) -join ', ')"
    } else { W "riot client missing at $rc" }
}
W 'keep done'
