$st='C:\Users\Public\WhatOS'
New-Item -ItemType Directory $st -Force | Out-Null
$log="$st\updates.log"
function St($m){ Set-Content "$st\wu.status" $m; $m | Add-Content $log }
"start $(whoami) $(Get-Date)" | Add-Content $log
if (Test-Path "$st\wu.all") {
 St 'Cleaning up after updates'
 if ((Get-ItemProperty HKLM:\SYSTEM\CurrentControlSet\Services\WinDefend -EA 0).Start -eq 4 -and (Test-Path HKLM:\SYSTEM\CurrentControlSet\Services\MDCoreSvc)) { Stop-Service MDCoreSvc -Force -EA 0; Set-ItemProperty HKLM:\SYSTEM\CurrentControlSet\Services\MDCoreSvc Start 4; "MDCoreSvc disabled" | Add-Content $log }
 try {
  $pd='C:\ProgramData\WhatOS'; $ap=@((Get-Content "$pd\state.json" -Raw -Encoding UTF8 | ConvertFrom-Json).applied)
  $mf=if(Test-Path "$pd\tweaks.json"){ "$pd\tweaks.json" } else { Join-Path $PSScriptRoot 'tweaks.json' }
  foreach($g in (Get-Content $mf -Raw -Encoding UTF8 | ConvertFrom-Json).groups){ if($ap -notcontains $g.id){ continue }
   foreach($o in $g.ops){ if($o.ps -eq 'datatasks'){ foreach($p in $o.tasks){ $x=Get-ScheduledTask -TaskPath ('\Microsoft\Windows\'+$p.Substring(0,$p.LastIndexOf('\')+1)) -TaskName $p.Substring($p.LastIndexOf('\')+1) -EA 0; if($x -and $x.State -ne 'Disabled'){ $x | Disable-ScheduledTask -EA 0 | Out-Null; "set again after update: $p" | Add-Content $log } } }; if(-not $o.s){ continue }; $k="HKLM:\SYSTEM\CurrentControlSet\Services\$($o.s)"
    if((Test-Path $k) -and (Get-ItemProperty $k).Start -ne $o.v){ Set-ItemProperty $k Start $o.v -Type DWord; if($o.v -eq 4){ Stop-Service $o.s -Force -EA 0 }; "set again after update: $($o.s)" | Add-Content $log } } }
 } catch { "services after update: $($_.Exception.Message)" | Add-Content $log }
 $r = dism /Online /Cleanup-Image /StartComponentCleanup /ResetBase /Quiet 2>&1; "cleanup exit $LASTEXITCODE" | Add-Content $log
 if((Get-ItemProperty HKLM:\SOFTWARE\Policies\Microsoft\Windows\OneDrive -EA 0).DisableFileSyncNGSC -eq 1){ foreach($f in "$env:windir\System32\OneDriveSetup.exe","$env:windir\SysWOW64\OneDriveSetup.exe"){ if(Test-Path $f){ takeown.exe /f $f /a 2>&1 | Out-Null; icacls.exe $f /grant '*S-1-5-32-544:F' 2>&1 | Out-Null; Remove-Item $f -Force -EA 0; "OneDrive setup removed: $(-not (Test-Path $f))" | Add-Content $log } } }
 Stop-Service wuauserv,bits -Force -EA 0
 Get-ChildItem "$env:windir\SoftwareDistribution\Download" -Force -EA 0 | Remove-Item -Recurse -Force -EA 0
 Remove-Item "$env:ProgramData\Microsoft\Windows\Start Menu\Programs\Accessories\Windows Media Player Legacy.lnk" -Force -EA 0
 "update files left $([int]((Get-ChildItem "$env:windir\SoftwareDistribution\Download" -Recurse -File -Force -EA 0 | measure Length -Sum).Sum/1MB)) MB" | Add-Content $log
 Set-Content "$st\cleanup.done" (Get-Date)
 Unregister-ScheduledTask -TaskName WhatOSUpdate -Confirm:$false -EA 0
 "end $(Get-Date)" | Add-Content $log
 exit
}
St 'Waiting for the internet'
for($i=0;$i -lt 86400;$i++){ try { $c=New-Object Net.Sockets.TcpClient; $c.Connect('1.1.1.1',443); $c.Close(); break } catch { Start-Sleep 2 } }
try {
 $us=New-Object -ComObject Microsoft.Update.Session; $us.ClientApplicationID='WhatOS'
 $seen=@{}
 foreach($ph in 'Driver','Software'){
 if($ph -eq 'Software'){ $prev=(Get-Item "$st\wu.done" -EA 0).LastWriteTime; Set-Content "$st\wu.done" (Get-Date); if(-not (Test-Path "$st\prep.done") -and (-not $prev -or $prev -gt (Get-CimInstance Win32_OperatingSystem).LastBootUpTime)){ "wu software after restart" | Add-Content $log; exit }
  if(-not (Test-Path "$st\prep.done")){
   "wu waiting for setup" | Add-Content $log; Start-Sleep 60
   for($i=0;$i -lt 7200 -and -not (Test-Path "$st\prep.done") -and @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | ? { $_.CommandLine -match 'whatos-prep' }).Count;$i++){ Start-Sleep 2 }
   if(Test-Path "$st\prep.done"){ "wu software after setup" | Add-Content $log; exit }
  } }
 for($round=1;$round -le 3;$round++){
  St $(if($ph -eq 'Driver'){ 'Looking for drivers' } else { 'Looking for Windows updates' })
  $sr=$us.CreateUpdateSearcher(); $sr.Online=$true
  $res=$sr.Search("IsInstalled=0 and IsHidden=0 and BrowseOnly=0 and Type='$ph'")
  $col=New-Object -ComObject Microsoft.Update.UpdateColl
  foreach($u in $res.Updates){ if($seen[$u.Identity.UpdateID]){ continue }; $seen[$u.Identity.UpdateID]=1; if($u.Title -notmatch 'Preview|Defender Antivirus|Security Intelligence' -or $u.Type -eq 2){ if(-not $u.EulaAccepted){ $u.AcceptEula() }; [void]$col.Add($u) } }
  "wu $ph round $round found $($col.Count)" | Add-Content $log
  if($col.Count -eq 0){ break }
  for($i=0;$i -lt $col.Count;$i++){
   $one=New-Object -ComObject Microsoft.Update.UpdateColl; [void]$one.Add($col.Item($i))
   $t=$col.Item($i).Title; if($t.Length -gt 70){ $t=$t.Substring(0,70)+'...' }
   St "Downloading $($i+1) of $($col.Count): $t"
   $dl=$us.CreateUpdateDownloader(); $dl.Updates=$one; [void]$dl.Download()
   St "Installing $($i+1) of $($col.Count): $t"
   $in=$us.CreateUpdateInstaller(); $in.Updates=$one; $r=$in.Install()
   "wu $($r.ResultCode) $($col.Item($i).Title)" | Add-Content $log
  }
 }
 }
} catch { "wu error $($_.Exception.Message)" | Add-Content $log }
Set-Content "$st\wu.done" (Get-Date)
Set-Content "$st\wu.all" (Get-Date)
"end $(Get-Date)" | Add-Content $log
