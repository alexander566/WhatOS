param([string]$Path)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$was = $true
try {
    $was = (Get-DiskImage -ImagePath $Path).Attached
    $im = if ($was) { Get-DiskImage -ImagePath $Path } else { Mount-DiskImage -ImagePath $Path -PassThru }
    $l = $null
    for ($i = 0; $i -lt 20 -and -not $l; $i++) { $l = ($im | Get-Volume -EA 0).DriveLetter; if (-not $l) { Start-Sleep -Milliseconds 300 } }
    if (-not $l) { throw 'Windows did not give the ISO a drive letter.' }
    $src = "${l}:"
    if (-not (Test-Path "$src\sources") -and (Test-Path "$src\x64\sources")) { $src = "$src\x64" }
    $f = 'install.wim', 'install.esd', 'install.swm' | % { "$src\sources\$_" } | ? { Test-Path $_ } | select -First 1
    if (-not $f) { @{ err = 'This ISO has no Windows image in it. Pick a Windows installer ISO.' } | ConvertTo-Json -Compress; return }
    if (-not (Test-Path "$src\sources\boot.wim")) { @{ err = 'This ISO has no sources\boot.wim, so a PC cannot start from it.' } | ConvertTo-Json -Compress; return }
    $s = [IO.File]::Open($f, 'Open', 'Read', 'ReadWrite')
    try {
        $b = New-Object byte[] 24
        [void]$s.Seek(0x48, 'Begin'); [void]$s.Read($b, 0, 24)
        $off = [BitConverter]::ToInt64($b, 8); $len = [BitConverter]::ToInt64($b, 16)
        if ($len -lt 2 -or $len -gt 50MB) { throw 'The Windows image could not be read.' }
        $x = New-Object byte[] $len
        [void]$s.Seek($off, 'Begin'); $n = 0
        while ($n -lt $len) { $r = $s.Read($x, $n, $len - $n); if ($r -le 0) { break }; $n += $r }
    } finally { $s.Close() }
    [xml]$d = [Text.Encoding]::Unicode.GetString($x).TrimStart([char]0xFEFF)
    $arch = @{ '0' = 'x86'; '9' = 'x64'; '12' = 'arm64' }
    $all = @(foreach ($g in $d.WIM.IMAGE) {
        [pscustomobject]@{ i = [int]$g.INDEX; name = [string]$g.NAME; arch = [string]$arch[[string]$g.WINDOWS.ARCH]; build = [string]$g.WINDOWS.VERSION.BUILD; size = [long]$g.TOTALBYTES }
    })
    $ok = @($all | ? { $_.arch -eq 'x64' })
    $cap = (Get-CimInstance Win32_OperatingSystem).Caption
    $want = if ($cap -notmatch 'Home') { ' Pro(fessional)?$' } else { ' Home$' }
    $p = $ok | ? { $_.name -match $want -and $_.name -notmatch ' N$| N |Single|Education' } | select -First 1
    if (-not $p) { $p = $ok | select -Last 1 }
    [pscustomobject]@{ images = $all; rec = $(if ($p) { $p.i } else { 0 }) } | ConvertTo-Json -Compress -Depth 4
} catch { @{ warn = $_.Exception.Message } | ConvertTo-Json -Compress }
finally { if (-not $was) { Dismount-DiskImage -ImagePath $Path -EA 0 | Out-Null } }
