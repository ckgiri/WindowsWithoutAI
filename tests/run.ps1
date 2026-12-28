# Tests the script on a copy of the registry paths under HKCU, so no Windows setting changes.
# -Real also applies and undoes everything on this PC. Use it only on a machine that can be thrown away.
param([switch]$Real)

Set-StrictMode -Version 2
$ErrorActionPreference = 'Stop'
$file = Join-Path (Split-Path $PSScriptRoot) 'WindowsWithoutAI.ps1'
. $file

$script:bad = 0
function Check($name, $ok) {
  if ($ok) { Write-Host "ok    $name" } else { $script:bad++; Write-Host "FAIL  $name" -ForegroundColor Red }
}
function Get-Tree($path) {
  if (-not (Test-Path $path)) { return '' }
  # Windows creates the certificate store keys itself when PowerShell checks a signature.
  $keys = @(@(Get-Item $path) + @(Get-ChildItem $path -Recurse) | Where-Object { $_.Name -notlike '*\Policies\Microsoft\SystemCertificates*' })
  @($keys | ForEach-Object {
      $k = $_; $k.Name
      foreach ($n in ($k.GetValueNames() | Sort-Object)) { "$n $($k.GetValueKind($n)) $($k.GetValue($n) -join ',')" }
    }) -join "`n"
}

$id = [guid]::NewGuid().ToString('N')
$script:TestPrefix = "Software\WindowsWithoutAI-Test-$id"
$script:TestSid = 'S-1-5-21-1-2-3-1001'
$script:DataDir = Join-Path ([IO.Path]::GetTempPath()) "wwai-$id"
$root = "HKCU:\$script:TestPrefix"
$reg = @($script:Items | Where-Object { $_.Type -eq 'Reg' })

try {
  $ids = @($script:Items | ForEach-Object { $_.Id })
  Check 'ids are unique' (@($ids | Select-Object -Unique).Count -eq $ids.Count)
  $names = @($script:Groups | ForEach-Object { $_.Name })
  Check 'every item has a known group' (-not @($script:Items | Where-Object { $names -notcontains $_.Group }).Count)
  Check 'every group has items' (-not @($names | Where-Object { @(Select-Items @($_) @()).Count -eq 0 }).Count)
  Check 'the script is plain ASCII' ([IO.File]::ReadAllText($file) -notmatch '[^\x00-\x7F]')

  New-Item "$root\User" -Force | Out-Null
  # Existing values that undo has to bring back, one of them with another type.
  New-Item "$root\Machine\SOFTWARE\Policies\Microsoft\Edge" -Force | Out-Null
  New-ItemProperty "$root\Machine\SOFTWARE\Policies\Microsoft\Edge" HubsSidebarEnabled -Value 1 -PropertyType DWord | Out-Null
  New-ItemProperty "$root\Machine\SOFTWARE\Policies\Microsoft\Edge" HomepageLocation -Value 'https://example.com' | Out-Null
  New-ItemProperty "$root\Machine\SOFTWARE\Policies\Microsoft\Edge" AIGenThemesEnabled -Value '%a%' -PropertyType ExpandString | Out-Null
  New-ItemProperty "$root\Machine\SOFTWARE\Policies\Microsoft\Edge" ComposeInlineEnabled -Value ([byte[]](7)) -PropertyType Binary | Out-Null
  New-ItemProperty "$root\Machine\SOFTWARE\Policies\Microsoft\Edge" CopilotPageContext -Value ([string[]]('a', 'b')) -PropertyType MultiString | Out-Null
  $start = Get-Tree $root

  Check 'preview reports no failure' ((Invoke-Apply $reg $true) -eq 0)
  Check 'preview changes nothing' ((Get-Tree $root) -eq $start)
  Check 'preview writes no undo file' (-not (Test-Path (Get-UndoPath)))

  Check 'apply reports no failure' ((Invoke-Apply $reg $false) -eq 0)
  Check 'everything is blocked' (-not @($reg | Where-Object { (Get-ItemState $_ $script:TestSid) -ne 'Blocked' }).Count)
  Check 'other values stay' ((Get-ItemProperty "$root\Machine\SOFTWARE\Policies\Microsoft\Edge").HomepageLocation -eq 'https://example.com')
  $saved = [IO.File]::ReadAllText((Get-UndoPath))
  [void](Invoke-Apply $reg $false)
  Check 'a second run keeps the undo file' ([IO.File]::ReadAllText((Get-UndoPath)) -eq $saved)

  Set-ItemProperty "$root\Machine\SOFTWARE\Policies\Microsoft\Edge" HubsSidebarEnabled -Value 5
  [void](Invoke-Apply $reg $false)
  Check 'a value that came back is blocked again' ((Get-ItemProperty "$root\Machine\SOFTWARE\Policies\Microsoft\Edge").HubsSidebarEnabled -eq 0)

  $during = Get-Tree $root
  [void](Invoke-Undo $reg $true)
  Check 'undo preview changes nothing' ((Get-Tree $root) -eq $during)
  Check 'undo of one group works' ((Invoke-Undo (Select-Items @('paint') @()) $false) -eq 0 -and -not (Test-Path "$root\Machine\SOFTWARE\Microsoft"))
  Check 'undo reports no failure' ((Invoke-Undo $reg $false) -eq 0)
  Check 'undo restores the registry completely' ((Get-Tree $root) -eq $start)
  Check 'undo removes the undo file' (-not (Test-Path (Get-UndoPath)))

  # A change made by someone else after apply.
  $notepad = @(Select-Items @('notepad') @())
  [void](Invoke-Apply $notepad $false)
  Set-RegValue $notepad[0] $script:TestSid 0 'DWord'
  [void](Invoke-Undo $notepad $false)
  Check 'undo leaves later changes alone' ((Get-RegValue $notepad[0] $script:TestSid).Value -eq 0)

  # An undo file with a key that is not part of the item.
  [void](Invoke-Apply (Select-Items @('clicktodo') @()) $false)
  New-Item "$root\Machine\Other" | Out-Null
  $u = [IO.File]::ReadAllText((Get-UndoPath)) | ConvertFrom-Json
  $u.changes[0].createdKeys = @('Other')
  Save-UndoFile $u.changes
  [void](Invoke-Undo $reg $false)
  Check 'undo ignores foreign keys in the undo file' (Test-Path "$root\Machine\Other")

  Check 'office is off by default' (-not @(Select-Items @() @() | Where-Object { $_.Group -eq 'office' }).Count)
  Check 'groups can come as one text' (@(Select-Items @('paint, notepad') @()).Count -eq 4)
  Check 'skip works' (-not @(Select-Items @() @('edge') | Where-Object { $_.Group -eq 'edge' }).Count)
  $message = try { Select-Items @('pain') @(); '' } catch { $_.Exception.Message }
  Check 'a wrong group name gives a clear error' ($message -like "Unknown group 'pain'*")
  Check 'the task repeats the chosen groups' ((Get-TaskArguments 'C:\a b\x.ps1' (Select-Items @('paint', 'edge') @())) -like '*-File "C:\a b\x.ps1" -Apply -Yes -Only paint,edge')
  Check 'the groups of the task can be read back' ((@(Get-GroupsFromArguments (Get-TaskArguments 'C:\a b\x.ps1' (Select-Items @('paint', 'edge') @()))) -join ',') -eq 'paint,edge')
  $order = @(Get-UndoOrder @($script:Items | ForEach-Object { [pscustomobject]@{ id = $_.Id } }) | ForEach-Object { $_.id })
  Check 'undo keeps every change' ($order.Count -eq $script:Items.Count)
  Check 'undo removes the Recall policy before it turns Recall on' ([array]::IndexOf($order, 'recall-feature') -gt [array]::IndexOf($order, 'recall-enable'))
  Check 'Insider switches have a note on every edition' ((Get-EditionNote ($script:Items | Where-Object { $_.Group -eq 'settings' }) 'enterprise') -eq 'Insider builds')
  Check 'supported switches have no note' (-not (Get-EditionNote ($script:Items | Where-Object { $_.Group -eq 'notepad' }) 'home'))
} finally {
  if (Test-Path $root) { Remove-Item $root -Recurse -Force }
  if (Test-Path $script:DataDir) { Remove-Item $script:DataDir -Recurse -Force }
}

if ($Real) {
  $exe = (Get-Process -Id $PID).Path
  $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
  function Get-Real {
    @('HKLM:\SOFTWARE\Policies', 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies', "Registry::HKEY_USERS\$sid\SOFTWARE\Policies" | ForEach-Object { Get-Tree $_ }) -join "`n"
  }
  $data = Join-Path $env:ProgramFiles 'WindowsWithoutAI'
  $all = 'copilot,recall,clicktodo,paint,notepad,settings,apps,edge,office'
  $start = Get-Real
  & $exe -NoProfile -ExecutionPolicy Bypass -File $file -Apply -Yes -KeepOff -Only $all | Out-Host
  Check 'real: apply exits with 0' ($LASTEXITCODE -eq 0)
  Check 'real: Edge switch is set' ((Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Edge').HubsSidebarEnabled -eq 0)

  # The task runs as SYSTEM and has to repair a switch.
  Set-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Edge' HubsSidebarEnabled -Value 1
  Start-ScheduledTask -TaskName WindowsWithoutAI
  $fixed = $false
  for ($i = 0; $i -lt 150 -and -not $fixed; $i++) {
    Start-Sleep -Seconds 1
    $fixed = (Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Edge').HubsSidebarEnabled -eq 0
  }
  Check 'real: the task turns a switch off again' $fixed
  for ($i = 0; $i -lt 60 -and (Get-ScheduledTask -TaskName WindowsWithoutAI).State -eq 'Running'; $i++) { Start-Sleep -Seconds 1 }

  & $exe -NoProfile -ExecutionPolicy Bypass -File $file -Undo -Yes -Only paint | Out-Host
  Check 'real: undo of one group keeps the task for the others' ((@(Get-TaskGroups) -join ',') -eq ($all -replace 'paint,', ''))
  Check 'real: undo of one group keeps the other switches' ((Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Edge').HubsSidebarEnabled -eq 0)

  & $exe -NoProfile -ExecutionPolicy Bypass -File $file -Undo -Yes | Out-Host
  Check 'real: undo exits with 0' ($LASTEXITCODE -eq 0)
  $end = Get-Real
  Check 'real: undo restores the registry completely' ($end -eq $start)
  if ($end -ne $start) { Compare-Object ($start -split "`n") ($end -split "`n") | Format-Table -AutoSize -Wrap | Out-String -Width 250 | Write-Host }
  Check 'real: undo removes the task' (-not (Get-ScheduledTask -TaskName WindowsWithoutAI -ErrorAction SilentlyContinue))
  Check 'real: undo removes the folder' (-not (Test-Path $data))
}

if ($script:bad) { Write-Host "$script:bad failed"; exit 1 }
Write-Host 'All tests passed.'
