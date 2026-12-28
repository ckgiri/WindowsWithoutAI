<#
.SYNOPSIS
  Turns off the AI features in Windows 11 with Microsoft's own switches, with a preview and undo.

.DESCRIPTION
  Run without options for a menu. Status and Preview change nothing and need no administrator rights.

.PARAMETER Status
  Shows which AI features are blocked.
.PARAMETER Apply
  Turns the AI features off.
.PARAMETER Undo
  Puts back what this script changed.
.PARAMETER Preview
  With Apply or Undo: lists the changes without making them.
.PARAMETER Only
  Works on these groups only: copilot, recall, clicktodo, paint, notepad, settings, apps, edge, office.
.PARAMETER Skip
  Leaves these groups alone.
.PARAMETER KeepOff
  With Apply: checks again after each sign-in, in case an update turned something back on.
.PARAMETER Yes
  Does not ask for confirmation.

.EXAMPLE
  .\WindowsWithoutAI.ps1 -Apply -Preview
.EXAMPLE
  .\WindowsWithoutAI.ps1 -Apply -Skip edge -KeepOff

.LINK
  https://github.com/ckgiri/WindowsWithoutAI
#>
[CmdletBinding()]
param(
  [switch]$Status,
  [switch]$Apply,
  [switch]$Undo,
  [switch]$Preview,
  [string[]]$Only = @(),
  [string[]]$Skip = @(),
  [switch]$KeepOff,
  [switch]$Yes
)

Set-StrictMode -Version 2
$ErrorActionPreference = 'Stop'

$script:Version = '1.0.1'
$script:TaskName = 'WindowsWithoutAI'
# Only administrators can write here, so nobody else can change the undo file or the script that the task runs.
$script:DataDir = Join-Path $env:ProgramFiles 'WindowsWithoutAI'
# The tests replace this prefix to work on a harmless copy of the registry paths.
$script:TestPrefix = $null
$script:TestSid = $null

$script:Groups = @(
  @{ Name = 'copilot'; Title = 'Copilot'; Default = $true; Warning = 'Removes the Copilot app for all accounts on this PC. Undo installs it for one account only.' }
  @{ Name = 'recall'; Title = 'Recall'; Default = $true; Warning = 'Windows deletes saved Recall snapshots. Undo cannot bring them back.' }
  @{ Name = 'clicktodo'; Title = 'Click to Do'; Default = $true; Warning = '' }
  @{ Name = 'paint'; Title = 'AI in Paint'; Default = $true; Warning = '' }
  @{ Name = 'notepad'; Title = 'AI in Notepad'; Default = $true; Warning = '' }
  @{ Name = 'settings'; Title = 'AI agent in Settings search'; Default = $true; Warning = '' }
  @{ Name = 'apps'; Title = 'Text and image generation for apps'; Default = $true; Warning = '' }
  @{ Name = 'edge'; Title = 'AI in Microsoft Edge'; Default = $true; Warning = 'Also hides the Edge sidebar. Edge will say it is managed by an organization.' }
  @{ Name = 'office'; Title = 'Office features that analyze documents'; Default = $false; Warning = 'Also turns off Designer, Translator, text predictions and automatic alt text.' }
)

$ai = 'SOFTWARE\Policies\Microsoft\Windows\WindowsAI'
$paint = 'SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Paint'
$edge = 'SOFTWARE\Policies\Microsoft\Edge'

# Id is stored in undo files: never rename or remove one. Editions says where Microsoft supports the switch,
# and Insider that Microsoft lists it for Windows Insider Preview builds.
$script:Items = @(
  @{ Id = 'copilot-app'; Group = 'copilot'; Type = 'App'; Name = 'Microsoft.Copilot'; StoreId = '9NHT9RB2F4HD'; Editions = 'all'; Title = 'Copilot app' }
  @{ Id = 'copilot-windows'; Group = 'copilot'; Type = 'Reg'; Hive = 'User'; Key = 'SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot'; Name = 'TurnOffWindowsCopilot'; Value = 1; Editions = 'pro'; Title = 'Older Copilot built into Windows' }
  @{ Id = 'recall-enable'; Group = 'recall'; Type = 'Reg'; Hive = 'Machine'; Key = $ai; Name = 'AllowRecallEnablement'; Value = 0; Editions = 'pro'; Title = 'Recall can be turned on' }
  @{ Id = 'recall-snapshots'; Group = 'recall'; Type = 'Reg'; Hive = 'Machine'; Key = $ai; Name = 'DisableAIDataAnalysis'; Value = 1; Editions = 'pro'; Title = 'Saving screen snapshots' }
  @{ Id = 'recall-feature'; Group = 'recall'; Type = 'Feature'; Name = 'Recall'; Editions = 'all'; Title = 'Recall Windows feature' }
  @{ Id = 'clicktodo'; Group = 'clicktodo'; Type = 'Reg'; Hive = 'Machine'; Key = $ai; Name = 'DisableClickToDo'; Value = 1; Editions = 'pro'; Insider = $true; Title = 'Click to Do' }
  @{ Id = 'paint-cocreator'; Group = 'paint'; Type = 'Reg'; Hive = 'Machine'; Key = $paint; Name = 'DisableCocreator'; Value = 1; Editions = 'pro'; Title = 'Cocreator' }
  @{ Id = 'paint-fill'; Group = 'paint'; Type = 'Reg'; Hive = 'Machine'; Key = $paint; Name = 'DisableGenerativeFill'; Value = 1; Editions = 'pro'; Title = 'Generative fill' }
  @{ Id = 'paint-image'; Group = 'paint'; Type = 'Reg'; Hive = 'Machine'; Key = $paint; Name = 'DisableImageCreator'; Value = 1; Editions = 'pro'; Title = 'Image Creator' }
  @{ Id = 'notepad'; Group = 'notepad'; Type = 'Reg'; Hive = 'Machine'; Key = 'SOFTWARE\Policies\WindowsNotepad'; Name = 'DisableAIFeatures'; Value = 1; Editions = 'all'; Title = 'Writing tools' }
  @{ Id = 'settings-agent'; Group = 'settings'; Type = 'Reg'; Hive = 'Machine'; Key = $ai; Name = 'DisableSettingsAgent'; Value = 1; Editions = 'enterprise'; Insider = $true; Title = 'AI agent in Settings search' }
  @{ Id = 'apps-models'; Group = 'apps'; Type = 'Reg'; Hive = 'Machine'; Key = 'SOFTWARE\Policies\Microsoft\Windows\AppPrivacy'; Name = 'LetAppsAccessSystemAIModels'; Value = 2; Editions = 'all'; Title = 'Apps using the AI models in Windows' }
  @{ Id = 'edge-toolbar'; Group = 'edge'; Type = 'Reg'; Hive = 'Machine'; Key = $edge; Name = 'Microsoft365CopilotChatIconEnabled'; Value = 0; Editions = 'all'; Title = 'Copilot button in the toolbar' }
  @{ Id = 'edge-sidebar'; Group = 'edge'; Type = 'Reg'; Hive = 'Machine'; Key = $edge; Name = 'HubsSidebarEnabled'; Value = 0; Editions = 'all'; Title = 'Sidebar' }
  @{ Id = 'edge-newtab'; Group = 'edge'; Type = 'Reg'; Hive = 'Machine'; Key = $edge; Name = 'CopilotNewTabPageEnabled'; Value = 0; Editions = 'all'; Title = 'Copilot new tab page' }
  @{ Id = 'edge-page'; Group = 'edge'; Type = 'Reg'; Hive = 'Machine'; Key = $edge; Name = 'CopilotPageContext'; Value = 0; Editions = 'all'; Title = 'Copilot reading pages' }
  @{ Id = 'edge-page-work'; Group = 'edge'; Type = 'Reg'; Hive = 'Machine'; Key = $edge; Name = 'EdgeEntraCopilotPageContext'; Value = 0; Editions = 'all'; Title = 'Copilot reading pages (work accounts)' }
  @{ Id = 'edge-history'; Group = 'edge'; Type = 'Reg'; Hive = 'Machine'; Key = $edge; Name = 'ShareBrowsingHistoryWithCopilotSearchAllowed'; Value = 0; Editions = 'all'; Title = 'Browsing history for Copilot Search' }
  @{ Id = 'edge-writing'; Group = 'edge'; Type = 'Reg'; Hive = 'Machine'; Key = $edge; Name = 'ComposeInlineEnabled'; Value = 0; Editions = 'all'; Title = 'AI writing' }
  @{ Id = 'edge-themes'; Group = 'edge'; Type = 'Reg'; Hive = 'Machine'; Key = $edge; Name = 'AIGenThemesEnabled'; Value = 0; Editions = 'all'; Title = 'AI themes' }
  @{ Id = 'edge-api'; Group = 'edge'; Type = 'Reg'; Hive = 'Machine'; Key = $edge; Name = 'BuiltInAIAPIsEnabled'; Value = 0; Editions = 'all'; Title = 'AI functions for websites' }
  @{ Id = 'edge-model'; Group = 'edge'; Type = 'Reg'; Hive = 'Machine'; Key = $edge; Name = 'GenAILocalFoundationalModelSettings'; Value = 1; Editions = 'all'; Title = 'AI model download' }
  @{ Id = 'office-content'; Group = 'office'; Type = 'Reg'; Hive = 'User'; Key = 'SOFTWARE\Policies\Microsoft\office\16.0\common\privacy'; Name = 'usercontentdisabled'; Value = 2; Editions = 'all'; Title = 'Features that analyze documents, such as Copilot' }
)

# --- Windows access ---

function Test-Admin {
  $me = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
  $me.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

# The person at the screen can differ from the administrator account that confirmed the elevation.
function Get-UserSid {
  if ($script:TestSid) { return $script:TestSid }
  $session = (Get-Process -Id $PID).SessionId
  try {
    foreach ($p in @(Get-CimInstance Win32_Process -Filter "Name='explorer.exe'")) {
      if ($session -ne 0 -and $p.SessionId -ne $session) { continue }
      $sid = (Invoke-CimMethod -InputObject $p -MethodName GetOwnerSid).Sid
      if ($sid) { return $sid }
    }
  } catch { Write-Verbose "Owner of explorer.exe not found: $_" }
  $own = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
  if ($own -ne 'S-1-5-18') { return $own }
}

function Get-RegTarget($item, $sid) {
  $view = if ([Environment]::Is64BitOperatingSystem) { 'Registry64' } else { 'Registry32' }
  if ($script:TestPrefix) {
    $base = [Microsoft.Win32.RegistryKey]::OpenBaseKey('CurrentUser', $view)
    return @{ Base = $base; Prefix = "$script:TestPrefix\$($item.Hive)\" }
  }
  if ($item.Hive -eq 'Machine') {
    return @{ Base = [Microsoft.Win32.RegistryKey]::OpenBaseKey('LocalMachine', $view); Prefix = '' }
  }
  if (-not $sid) { throw 'No signed-in user found.' }
  $base = [Microsoft.Win32.RegistryKey]::OpenBaseKey('Users', $view)
  $hive = $base.OpenSubKey($sid)
  if (-not $hive) { throw "The user $sid is not signed in." }
  $hive.Close()
  @{ Base = $base; Prefix = "$sid\" }
}

function Get-RegValue($item, $sid) {
  $t = Get-RegTarget $item $sid
  $key = $t.Base.OpenSubKey($t.Prefix + $item.Key)
  if (-not $key) { return $null }
  try {
    if ($key.GetValueNames() -notcontains $item.Name) { return $null }
    @{
      Kind = $key.GetValueKind($item.Name).ToString()
      Value = $key.GetValue($item.Name, $null, 'DoNotExpandEnvironmentNames')
    }
  } finally { $key.Close() }
}

function Set-RegValue($item, $sid, $value, $kind) {
  $t = Get-RegTarget $item $sid
  $key = $t.Base.CreateSubKey($t.Prefix + $item.Key)
  try { $key.SetValue($item.Name, $value, $kind) } finally { $key.Close() }
}

# The parts of the key path that do not exist yet, longest first.
function Get-MissingKeys($item, $sid) {
  $t = Get-RegTarget $item $sid
  $path = $item.Key
  while ($path) {
    $key = $t.Base.OpenSubKey($t.Prefix + $path)
    if ($key) { $key.Close(); break }
    $path
    $path = if ($path.Contains('\')) { $path.Substring(0, $path.LastIndexOf('\')) } else { '' }
  }
}

function Remove-RegValue($item, $sid, $createdKeys) {
  $t = Get-RegTarget $item $sid
  $key = $t.Base.OpenSubKey($t.Prefix + $item.Key, $true)
  if ($key) { try { $key.DeleteValue($item.Name, $false) } finally { $key.Close() } }
  foreach ($path in $createdKeys) {
    if ($path -ne $item.Key -and -not $item.Key.StartsWith("$path\")) { continue }
    $key = $t.Base.OpenSubKey($t.Prefix + $path)
    if (-not $key) { continue }
    $empty = $key.ValueCount -eq 0 -and $key.SubKeyCount -eq 0
    $key.Close()
    if (-not $empty) { break }
    $t.Base.DeleteSubKey($t.Prefix + $path, $false)
  }
}

function Import-Appx {
  if ($PSVersionTable.PSVersion.Major -ge 6) {
    Import-Module Appx -UseWindowsPowerShell -WarningAction SilentlyContinue
  }
}

function Get-App($name) {
  Import-Appx
  if (Test-Admin) { @(Get-AppxPackage -AllUsers -Name $name) } else { @(Get-AppxPackage -Name $name) }
}

function Remove-App($name) {
  Import-Appx
  foreach ($p in @(Get-AppxProvisionedPackage -Online | Where-Object { $_.DisplayName -eq $name })) {
    Remove-AppxProvisionedPackage -Online -PackageName $p.PackageName | Out-Null
  }
  foreach ($p in (Get-App $name)) { Remove-AppxPackage -Package $p.PackageFullName -AllUsers }
}

function Install-App($storeId) {
  if (-not (Get-Command winget -ErrorAction SilentlyContinue)) { throw "Install it from https://apps.microsoft.com/detail/$storeId" }
  winget install --id $storeId --source msstore --accept-package-agreements --accept-source-agreements | Out-Host
  if ($LASTEXITCODE -ne 0) { throw "winget failed. Install it from https://apps.microsoft.com/detail/$storeId" }
}

function Get-FeatureState($name) {
  # Listing all features can take over a minute, so ask for this one only.
  try { $f = @(Get-WindowsOptionalFeature -Online -FeatureName $name | Where-Object { $_ }) }
  catch {
    # 0x800f080c: this Windows does not know the feature.
    if ($_.Exception.HResult -eq 0x800f080c -or $_.Exception.Message -match '800f080c') { return }
    throw
  }
  if ($f.Count) { $f[0].State.ToString() }
}

function Set-Feature($name, [bool]$on) {
  if ($on) { Enable-WindowsOptionalFeature -Online -FeatureName $name -NoRestart -WarningAction SilentlyContinue | Out-Null }
  else { Disable-WindowsOptionalFeature -Online -FeatureName $name -NoRestart -WarningAction SilentlyContinue | Out-Null }
}

function Get-Edition {
  $id = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').EditionID
  if ($id -like 'Core*') { 'home' } elseif ($id -like 'Professional*') { 'pro' } else { 'enterprise' }
}

# --- Undo file ---

function Get-UndoPath { Join-Path $script:DataDir 'undo.json' }

function Read-UndoFile {
  $path = Get-UndoPath
  if (-not (Test-Path -LiteralPath $path)) { return @() }
  $data = [IO.File]::ReadAllText($path) | ConvertFrom-Json
  @($data.changes)
}

function Save-UndoFile($changes) {
  $path = Get-UndoPath
  if (@($changes).Count -eq 0) {
    if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path }
    return
  }
  if (-not (Test-Path -LiteralPath $script:DataDir)) { New-Item -ItemType Directory -Path $script:DataDir | Out-Null }
  $json = ConvertTo-Json -InputObject @{ version = 1; changes = @($changes) } -Depth 6
  # A crash during the write must not destroy the earlier undo file.
  [IO.File]::WriteAllText("$path.new", $json)
  Move-Item -LiteralPath "$path.new" -Destination $path -Force
}

# --- State and changes ---

# Blocked, Not blocked, Not on this PC, or Needs administrator
function Get-ItemState($item, $sid) {
  switch ($item.Type) {
    'Reg' {
      $now = Get-RegValue $item $sid
      if ($now -and $now.Kind -eq 'DWord' -and $now.Value -eq $item.Value) { 'Blocked' } else { 'Not blocked' }
    }
    'App' { if (@(Get-App $item.Name).Count) { 'Not blocked' } else { 'Not on this PC' } }
    'Feature' {
      if (-not (Test-Admin)) { return 'Needs administrator' }
      $state = Get-FeatureState $item.Name
      if (-not $state) { 'Not on this PC' } elseif ($state -like 'Enable*') { 'Not blocked' } else { 'Blocked' }
    }
  }
}

function Get-EditionNote($item, $edition) {
  $notes = @()
  if ($item.Editions -eq 'pro' -and $edition -eq 'home') { $notes += 'Pro or higher' }
  if ($item.Editions -eq 'enterprise' -and $edition -ne 'enterprise') { $notes += 'Enterprise or Education' }
  if ($item.ContainsKey('Insider')) { $notes += 'Insider builds' }
  $notes -join ', '
}

function Select-Items([string[]]$only, [string[]]$skip, [switch]$all) {
  # "powershell -File" passes a,b as one text.
  $only = @($only | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
  $skip = @($skip | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
  $names = @($script:Groups | ForEach-Object { $_.Name })
  foreach ($g in $only + $skip) {
    if ($names -notcontains $g) { throw "Unknown group '$g'. Groups: $($names -join ', ')" }
  }
  $chosen = @($script:Groups | Where-Object {
      $wanted = if ($only.Count) { $only -contains $_.Name } else { $all -or $_.Default }
      $wanted -and $skip -notcontains $_.Name
    } | ForEach-Object { $_.Name })
  @($script:Items | Where-Object { $chosen -contains $_.Group })
}

function Write-Line($state, $title, $note) {
  $color = switch ($state) {
    'Blocked' { 'Green' } 'Done' { 'Green' } 'Restored' { 'Green' } 'Not blocked' { 'Yellow' }
    'Would change' { 'Cyan' } 'Failed' { 'Red' } default { 'Gray' }
  }
  Write-Host ('  {0,-20}' -f $state) -ForegroundColor $color -NoNewline
  Write-Host $title -NoNewline
  if ($note) { Write-Host "  ($note)" -ForegroundColor DarkGray } else { Write-Host '' }
}

function Write-GroupTitle($name) {
  $g = $script:Groups | Where-Object { $_.Name -eq $name }
  Write-Host ''
  Write-Host "$($g.Title) [$($g.Name)]"
}

function Show-EditionHint($items, $edition) {
  if (@($items | Where-Object { Get-EditionNote $_ $edition }).Count) {
    Write-Host ''
    Write-Host 'Your Windows may ignore switches with a note such as "Pro or higher" or "Insider builds".' -ForegroundColor DarkGray
  }
}

function Show-Status($items) {
  $sid = Get-UserSid
  $edition = Get-Edition
  $group = ''
  foreach ($item in $items) {
    if ($item.Group -ne $group) { $group = $item.Group; Write-GroupTitle $group }
    try { Write-Line (Get-ItemState $item $sid) $item.Title (Get-EditionNote $item $edition) }
    catch { Write-Line 'Failed' $item.Title $_.Exception.Message }
  }
  Show-EditionHint $items $edition
  Write-Host ''
}

# Returns the number of failures. Each old value is saved before it is changed.
function Invoke-Apply($items, [bool]$preview) {
  $sid = Get-UserSid
  $edition = Get-Edition
  $group = ''
  $failed = 0
  $changes = @(Read-UndoFile)
  foreach ($item in $items) {
    if ($item.Group -ne $group) { $group = $item.Group; Write-GroupTitle $group }
    $before = $changes
    try {
      $state = Get-ItemState $item $sid
      if ($state -ne 'Not blocked') { Write-Line $state $item.Title ''; continue }
      if ($preview) { Write-Line 'Would change' $item.Title (Get-EditionNote $item $edition); continue }

      $owner = if ($item.Type -eq 'Reg' -and $item.Hive -eq 'User') { $sid } else { '' }
      # The first saved value is the original one, so later runs keep it.
      if (-not @($changes | Where-Object { $_.id -eq $item.Id -and $_.sid -eq $owner }).Count) {
        $change = @{ id = $item.Id; sid = $owner; kind = ''; value = $null; createdKeys = @() }
        if ($item.Type -eq 'Reg') {
          $old = Get-RegValue $item $sid
          if ($old) { $change.kind = $old.Kind; $change.value = $old.Value }
          $change.createdKeys = @(Get-MissingKeys $item $sid)
        }
        $changes = @($changes) + [pscustomobject]$change
        Save-UndoFile $changes
      }
      switch ($item.Type) {
        'Reg' { Set-RegValue $item $sid $item.Value 'DWord' }
        'App' { Remove-App $item.Name }
        'Feature' { Set-Feature $item.Name $false }
      }
      if ((Get-ItemState $item $sid) -eq 'Not blocked') { throw 'Windows did not accept the change.' }
      Write-Line 'Done' $item.Title (Get-EditionNote $item $edition)
    } catch {
      $failed++
      Write-Line 'Failed' $item.Title $_.Exception.Message
      if (@($before).Count -ne @($changes).Count -and (Get-ItemState $item $sid) -eq 'Not blocked') {
        $changes = @($before)
        Save-UndoFile $changes
      }
    }
  }
  Show-EditionHint $items $edition
  Write-Host ''
  $failed
}

function Restore-Change($item, $change) {
  switch ($item.Type) {
    'Reg' {
      if ($change.kind) {
        $value = switch ($change.kind) {
          'DWord' { [int]$change.value } 'QWord' { [long]$change.value }
          'Binary' { , [byte[]]@($change.value) } 'MultiString' { , [string[]]@($change.value) }
          default { [string]$change.value }
        }
        Set-RegValue $item $change.sid $value $change.kind
      } else { Remove-RegValue $item $change.sid @($change.createdKeys) }
    }
    'App' {
      if (-not @(Get-App $item.Name).Count) {
        Install-App $item.StoreId
        Write-Host "  Installed for this account only. Other accounts: https://apps.microsoft.com/detail/$($item.StoreId)" -ForegroundColor Yellow
      }
    }
    'Feature' { Set-Feature $item.Name $true }
  }
}

# Newest first, so that created keys are empty when their turn comes. Policies go before features and apps,
# because Windows can refuse to turn Recall on while its policy still blocks it.
function Get-UndoOrder($changes) {
  $list = @($changes)
  [array]::Reverse($list)
  $policies = @($script:Items | Where-Object { $_.Type -eq 'Reg' } | ForEach-Object { $_.Id })
  @($list | Where-Object { $policies -contains $_.id }) + @($list | Where-Object { $policies -notcontains $_.id })
}

function Invoke-Undo($items, [bool]$preview) {
  $failed = 0
  $changes = @(Read-UndoFile)
  if (-not $changes.Count) { Write-Host 'Nothing to undo.'; return 0 }
  $order = @(Get-UndoOrder $changes)
  Write-Host ''
  foreach ($change in $order) {
    $item = $items | Where-Object { $_.Id -eq $change.id }
    if (-not $item) { continue }
    try {
      if ($change.sid -and $change.sid -notmatch '^S-1-(5-21|12-1)-[\d-]+$') { throw 'The undo file is damaged.' }
      if ($item.Type -eq 'Reg' -and (Get-ItemState $item $change.sid) -ne 'Blocked') {
        Write-Line 'Left alone' $item.Title 'changed by something else since'
      } elseif ($preview) { Write-Line 'Would change' $item.Title ''; continue }
      else { Restore-Change $item $change; Write-Line 'Restored' $item.Title '' }
      if ($preview) { continue }
      $changes = @($changes | Where-Object { -not ($_.id -eq $change.id -and $_.sid -eq $change.sid) })
      Save-UndoFile $changes
    } catch {
      $failed++
      Write-Line 'Failed' $item.Title $_.Exception.Message
    }
  }
  Write-Host ''
  $failed
}

# --- Check after each sign-in ---

function Get-TaskArguments($path, $items) {
  $groups = @($items | ForEach-Object { $_.Group } | Select-Object -Unique) -join ','
  "-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$path`" -Apply -Yes -Only $groups"
}

function Get-GroupsFromArguments([string]$arguments) {
  if ($arguments -notmatch '-Only (\S+)') { return }
  $names = @($script:Groups | ForEach-Object { $_.Name })
  $Matches[1] -split ',' | Where-Object { $names -contains $_ }
}

function Get-TaskGroups {
  $task = Get-ScheduledTask -TaskName $script:TaskName -ErrorAction SilentlyContinue
  if ($task) { Get-GroupsFromArguments $task.Actions[0].Arguments }
}

# After an undo of some groups, the check goes on for the others.
function Update-Task($undone) {
  $names = @($undone | ForEach-Object { $_.Group })
  $rest = @(Get-TaskGroups | Where-Object { $names -notcontains $_ })
  $copy = Join-Path $script:DataDir 'WindowsWithoutAI.ps1'
  if (-not $rest.Count -or -not (Test-Path -LiteralPath $copy)) { Uninstall-Task; return }
  # A check that still runs would block things again during the undo.
  Stop-ScheduledTask -TaskName $script:TaskName -ErrorAction SilentlyContinue
  Install-Task $copy (Select-Items $rest @())
  Write-Host "The check after each sign-in goes on for: $($rest -join ', ')"
}

function Install-Task($source, $items) {
  if (-not (Test-Path -LiteralPath $script:DataDir)) { New-Item -ItemType Directory -Path $script:DataDir | Out-Null }
  $copy = Join-Path $script:DataDir 'WindowsWithoutAI.ps1'
  if ($source -ne $copy) { Copy-Item -LiteralPath $source -Destination $copy -Force }
  $exe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
  $trigger = New-ScheduledTaskTrigger -AtLogOn
  $trigger.Delay = 'PT1M'
  $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 15)
  Register-ScheduledTask -TaskName $script:TaskName -Force -Trigger $trigger -Settings $settings `
    -Description 'Keeps the AI features off that WindowsWithoutAI turned off.' `
    -Action (New-ScheduledTaskAction -Execute $exe -Argument (Get-TaskArguments $copy $items)) `
    -Principal (New-ScheduledTaskPrincipal -UserId 'S-1-5-18' -LogonType ServiceAccount -RunLevel Highest) | Out-Null
}

function Uninstall-Task {
  if (Get-ScheduledTask -TaskName $script:TaskName -ErrorAction SilentlyContinue) {
    # A check that still runs would block things again during the undo.
    Stop-ScheduledTask -TaskName $script:TaskName -ErrorAction SilentlyContinue
    Unregister-ScheduledTask -TaskName $script:TaskName -Confirm:$false
    Write-Host 'The check after each sign-in is removed.'
  }
  $copy = Join-Path $script:DataDir 'WindowsWithoutAI.ps1'
  if (Test-Path -LiteralPath $copy) { Remove-Item -LiteralPath $copy }
  if ((Test-Path -LiteralPath $script:DataDir) -and -not @(Get-ChildItem -LiteralPath $script:DataDir -Force).Count) {
    Remove-Item -LiteralPath $script:DataDir
  }
}

# --- Commands ---

function Confirm-Choice($question) { (Read-Host "$question [y/N]").Trim() -match '^(y|yes)$' }

function Show-Warnings($items) {
  $names = @($items | ForEach-Object { $_.Group } | Select-Object -Unique)
  foreach ($g in $script:Groups) {
    if ($names -contains $g.Name -and $g.Warning) { Write-Host "  $($g.Title): $($g.Warning)" -ForegroundColor Yellow }
  }
}

function Assert-Admin {
  if (Test-Admin) { return }
  throw 'This needs administrator rights. Right-click Start, choose "Terminal (Admin)", and run the script again there.'
}

function Invoke-Menu {
  Show-Status $script:Items
  Write-Host '  1  Turn AI off'
  Write-Host '  2  Turn AI off and check again after each sign-in'
  Write-Host '  3  Choose what to turn off'
  Write-Host '  4  Preview, changes nothing'
  Write-Host '  5  Undo'
  Write-Host '  6  Quit'
  Write-Host ''
  switch ((Read-Host 'Number').Trim()) {
    '1' { Invoke-Main 'Apply' @() @() $false $false $false }
    '2' { Invoke-Main 'Apply' @() @() $false $true $false }
    '3' {
      Write-Host "Groups: $(@($script:Groups | ForEach-Object { $_.Name }) -join ', ')"
      $picked = (Read-Host 'Groups to turn off, with commas between them').Trim()
      if ($picked) { Invoke-Main 'Apply' @($picked) @() $false $false $false } else { 0 }
    }
    '4' { Invoke-Main 'Apply' @() @() $true $false $false }
    '5' { Invoke-Main 'Undo' @() @() $false $false $false }
    default { 0 }
  }
}

function Invoke-Main($command, [string[]]$only, [string[]]$skip, [bool]$preview, [bool]$keepOff, [bool]$yes) {
  $items = @(Select-Items $only $skip -all:($command -ne 'Apply'))
  if (-not $items.Count) { throw 'No groups left to work on.' }
  if ($command -eq 'Status') { Show-Status $items; return 0 }
  if ($preview) {
    if ($command -eq 'Undo') { return Invoke-Undo $items $true }
    Show-Warnings $items
    return Invoke-Apply $items $true
  }
  Assert-Admin
  if ($command -eq 'Undo') {
    if (-not $yes -and -not (Confirm-Choice 'Put back what this script changed?')) { return 0 }
    # The task would block everything again at the next sign-in.
    Update-Task $items
    $failed = Invoke-Undo $items $false
    if (-not @(Get-TaskGroups).Count) { Uninstall-Task }
  } else {
    if ($keepOff -and -not $script:SourcePath) { throw 'KeepOff needs the script as a file. Download it first.' }
    Show-Warnings $items
    if (-not $yes -and -not (Confirm-Choice 'Turn these AI features off?')) { return 0 }
    $failed = Invoke-Apply $items $false
    if ($keepOff) { Install-Task $script:SourcePath $items; Write-Host 'It checks again after each sign-in.' }
  }
  if ($failed) { Write-Host "$failed not changed, see above." -ForegroundColor Red }
  Write-Host 'Restart the PC to finish.'
  $failed
}

$script:SourcePath = $PSCommandPath

# The tests load the functions with a dot and run no command.
if ($MyInvocation.InvocationName -ne '.') {
  if (@($Status, $Apply, $Undo | Where-Object { $_ }).Count -gt 1) { throw 'Use one of -Status, -Apply and -Undo.' }
  if ($KeepOff -and -not $Apply) { throw '-KeepOff works with -Apply.' }
  Write-Host "WindowsWithoutAI $script:Version"
  $failures = if ($Status) { Invoke-Main 'Status' $Only $Skip $false $false $false }
  elseif ($Apply -or ($Preview -and -not $Undo)) { Invoke-Main 'Apply' $Only $Skip $Preview $KeepOff $Yes }
  elseif ($Undo) { Invoke-Main 'Undo' $Only $Skip $Preview $false $Yes }
  else { Invoke-Menu }
  # "exit" would close the window when the script runs as a script block.
  if ($failures -and $MyInvocation.MyCommand.CommandType -eq 'ExternalScript') { exit 1 }
}
