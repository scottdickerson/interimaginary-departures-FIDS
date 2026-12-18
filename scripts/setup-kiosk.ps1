<#
Configures Windows Assigned Access for the departures board (the Electron app from `yarn dist:win`).
Works on Windows 10 (Pro/Enterprise/Education, version 1809 or later) and Windows 11.
Windows creates its own kiosk account and signs into it automatically at boot.

-Mode Restricted (default)  Restricted user experience: Windows auto-launches the app on a
                       locked-down desktop (taskbar hidden, empty Start, only this app allowed to
                       run). Windows does not relaunch the app if it quits. On Windows 10 the
                       desktop behind the app is a full-screen, empty Start screen.
-Mode Kiosk            Windows 11 only. Single-app kiosk: Windows runs only the app and relaunches
                       it if it closes. It reported "We weren't able to start your app" for a
                       similar Electron app.

Both modes also set machine-wide policies (every account, including admins):
  - Touch lockdown: no swipe-in from any screen edge (AllowEdgeSwipe=0), no Widgets board
    (AllowNewsAndInterests=0; on Windows 10 the taskbar news feed, EnableFeeds=0), no Store apps running in the background (LetAppsRunInBackground=2),
    no automatic Store app updates (AutoDownload=2; update them by hand from the Store as an admin),
    Edge doesn't start on its own (StartupBoostEnabled=0, BackgroundModeEnabled=0), and Office's
    "Office Feature Updates" scheduled tasks are disabled, as are the services and scheduled
    tasks of Dell's preinstalled helpers, anything under Program Files\Dell (-Remove does not
    re-enable any of these).
    Search stays on for admins; kiosk-user-settings.ps1 hides the search box in the kiosk account only.
  - No Xbox Game Bar: game recording off (AllowGameDVR=0), and the Game Bar app is uninstalled
    for every account. It treats fullscreen kiosk apps as games, and its background task
    caused "blocked" popups in restricted mode on the HCHM Extraordinary Stories kiosk.
  - Windows Update: no update notifications or restart warnings; updates install and the PC
    restarts daily at -UpdateHour (default 3 = 3 AM). The kiosk signs back in on its own.
    With -NoUpdates, automatic updates are turned off instead (NoAutoUpdate=1); run Windows
    Update by hand from an admin account now and then. Rerunning without -NoUpdates switches
    back to the nightly schedule. Windows 10 gets no updates since October 2025 unless the PC
    has Extended Security Updates, so use -NoUpdates there.
  - Nightly restart: a "Kiosk Nightly Reboot" scheduled task restarts the PC every day at
    -RebootHour (default 4 = 4 AM), with or without updates (Windows Update alone only restarts
    when an update needs it). An hour after -UpdateHour by default, so updates have time to
    install first. -Remove deletes the task.
  - No Windows Security notifications (Defender keeps running) and no crash dialogs.
  - Power: never sleep, never turn off the display, hibernate off.
-Remove clears the policies (power settings are left as they are, and removed apps aren't
reinstalled; get them back from the Microsoft Store if needed).

The flights API (node server.js in the interimaginary-departures-api repository) is not part of
the kiosk account: it runs from its boot-time scheduled task under the admin account
("Scheduled Task to Start API Server.xml"), which Assigned Access does not restrict. Disable the
old tasks from "Scheduled Task to Start UI Server.xml" and
"Scheduled Task to Start Gate Monitor Browser.xml"; the Electron app replaces both.

Per-account popups (notifications, backup reminder, "finish setting up", OneDrive) are handled
by kiosk-user-settings.ps1, which runs while the kiosk account is signed out.

Must run as SYSTEM (not just Administrator). From an admin Command Prompt:
  PsExec.exe -i -s powershell.exe
then in that window:
  powershell -ExecutionPolicy Bypass -File <repo>\scripts\setup-kiosk.ps1 [-Mode Restricted]
Restart afterwards. Staff exit on Windows 10: Ctrl+Alt+Del, Sign out. On Windows 11: Ctrl+Alt+Del,
Lock (or Win+L), then sign in as admin. In Restricted mode Windows 11 removes Sign out from that
screen (its "Remove Logoff" policy), and the kiosk account stays signed in behind the lock;
"quser" then "logoff <ID>" from an admin PowerShell signs it out.

To remove it, run the same way with -Remove (or run remove-kiosk.ps1), then restart.
#>
param(
  [string]$AppPath = 'C:\Program Files\Departures FIDS\Departures FIDS.exe',
  [ValidateSet('Kiosk', 'Restricted')]
  [string]$Mode = 'Restricted',
  [ValidateRange(0, 23)]
  [int]$UpdateHour = 3,
  [ValidateRange(0, 23)]
  [int]$RebootHour = 4,
  [switch]$NoUpdates,
  [switch]$Remove
)
$ErrorActionPreference = 'Stop'

if ([Security.Principal.WindowsIdentity]::GetCurrent().Name -ne 'NT AUTHORITY\SYSTEM') {
  throw 'Run this as SYSTEM: open an admin Command Prompt, run "PsExec.exe -i -s powershell.exe", and run the script from that window.'
}

# Windows 11 is build 22000 or later. Its Assigned Access XML differs from Windows 10's.
$win11 = [Environment]::OSVersion.Version.Build -ge 22000
if (-not $win11 -and $Mode -eq 'Kiosk' -and -not $Remove) {
  throw '-Mode Kiosk needs Windows 11 (v4:ClassicAppPath). Use -Mode Restricted on Windows 10.'
}

$obj = Get-CimInstance -Namespace 'root\cimv2\mdm\dmmap' -ClassName 'MDM_AssignedAccess'

$wu = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
$policies = @(
  # Touch gestures can't open the Windows shell.
  @{ Key = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\EdgeUI'; Name = 'AllowEdgeSwipe'; Value = 0 }
  # No Widgets board (WidgetBoard.exe), which restricted mode would otherwise block with a popup.
  @{ Key = 'HKLM:\SOFTWARE\Policies\Microsoft\Dsh'; Name = 'AllowNewsAndInterests'; Value = 0 }
  # Windows 10's version of the same thing: the taskbar "News and interests" feed.
  @{ Key = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Feeds'; Name = 'EnableFeeds'; Value = 0 }
  # Store apps can't run in the background (2 = Force Deny), so backgroundTaskHost.exe isn't launched for them.
  @{ Key = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy'; Name = 'LetAppsRunInBackground'; Value = 2 }
  # Store apps don't update themselves (2 = off). A freshly updated app starts in the kiosk account, where restricted mode blocks it with a popup.
  @{ Key = 'HKLM:\SOFTWARE\Policies\Microsoft\WindowsStore'; Name = 'AutoDownload'; Value = 2 }
  # Edge doesn't start on its own: no preload at sign-in, no running in the background. Restricted mode blocks msedge.exe with a popup.
  @{ Key = 'HKLM:\SOFTWARE\Policies\Microsoft\Edge'; Name = 'StartupBoostEnabled'; Value = 0 }
  @{ Key = 'HKLM:\SOFTWARE\Policies\Microsoft\Edge'; Name = 'BackgroundModeEnabled'; Value = 0 }
  # No Windows game recording, which Xbox Game Bar is built on.
  @{ Key = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\GameDVR'; Name = 'AllowGameDVR'; Value = 0 }
  # Windows Update: no notifications (2 = none, including restart warnings) ...
  @{ Key = $wu; Name = 'SetUpdateNotificationLevel'; Value = 1 }
  @{ Key = $wu; Name = 'UpdateNotificationLevel'; Value = 2 }
  # No Windows Security popups (protection stays on) and no "has stopped working" dialogs.
  @{ Key = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender Security Center\Notifications'; Name = 'DisableNotifications'; Value = 1 }
  @{ Key = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Error Reporting'; Name = 'DontShowUI'; Value = 1 }
)

# Windows Update schedule: auto-install with a daily (0 = every day) restart at $UpdateHour ...
$updateSchedule = @(
  @{ Key = "$wu\AU"; Name = 'AUOptions'; Value = 4 }
  @{ Key = "$wu\AU"; Name = 'ScheduledInstallDay'; Value = 0 }
  @{ Key = "$wu\AU"; Name = 'ScheduledInstallTime'; Value = $UpdateHour }
)
# ... or, with -NoUpdates, no automatic updates at all.
$updatesOff = @(
  @{ Key = "$wu\AU"; Name = 'NoAutoUpdate'; Value = 1 }
)
# Set the chosen one; the other goes on the cleared list so switching modes doesn't leave both.
if ($NoUpdates) { $policies += $updatesOff; $unusedUpdates = $updateSchedule }
else { $policies += $updateSchedule; $unusedUpdates = $updatesOff }

# Set by earlier versions of this script; always cleared now. DisableSearch was machine-wide and
# took Search away from admins too.
$retired = @(
  @{ Key = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search'; Name = 'DisableSearch' }
) + $unusedUpdates

$rebootTask = 'Kiosk Nightly Reboot'

if ($Remove) {
  Unregister-ScheduledTask -TaskName $rebootTask -Confirm:$false -ErrorAction SilentlyContinue
  $obj.Configuration = $null
  Set-CimInstance -CimInstance $obj
  foreach ($p in $policies + $retired) {
    Remove-ItemProperty -Path $p.Key -Name $p.Name -ErrorAction SilentlyContinue
  }
  Write-Host 'Kiosk mode and kiosk policies removed. Restart to apply.'
  return
}

if (-not (Test-Path $AppPath)) {
  throw "App not found at $AppPath. Copy dist\win-unpacked to C:\Program Files\Departures FIDS, or pass -AppPath."
}

$escapedPath = [System.Security.SecurityElement]::Escape($AppPath)

if ($Mode -eq 'Kiosk') {
  $profileXml = @"
      <KioskModeApp v4:ClassicAppPath="$escapedPath" />
"@
} else {
  # Windows 11 takes an empty pin list; Windows 10 doesn't know StartPins and must be given a
  # Start layout, here one with no tiles.
  if ($win11) {
    $startXml = '<v5:StartPins><![CDATA[{ "pinnedList": [] }]]></v5:StartPins>'
  } else {
    $startXml = '<StartLayout><![CDATA[<LayoutModificationTemplate xmlns:defaultlayout="http://schemas.microsoft.com/Start/2014/FullDefaultLayout" xmlns:start="http://schemas.microsoft.com/Start/2014/StartLayout" Version="1" xmlns="http://schemas.microsoft.com/Start/2014/LayoutModification"><LayoutOptions StartTileGroupCellWidth="6" /><DefaultLayoutOverride><StartLayoutCollection><defaultlayout:StartLayout GroupCellWidth="6" /></StartLayoutCollection></DefaultLayoutOverride></LayoutModificationTemplate>]]></StartLayout>'
  }
  # Element order follows Microsoft's samples: AllAppsList, StartPins/StartLayout, Taskbar.
  $profileXml = @"
      <AllAppsList>
        <AllowedApps>
          <App DesktopAppPath="$escapedPath" rs5:AutoLaunch="true" />
          <!-- Windows' host for Store apps' background tasks; blocking it only causes popups. -->
          <App DesktopAppPath="%windir%\System32\backgroundTaskHost.exe" />
        </AllowedApps>
      </AllAppsList>
      $startXml
      <Taskbar ShowTaskbar="false" />
"@
}

# The v4/v5 schema versions are Windows 11 additions, so a Windows 10 config leaves them out.
$win11Namespaces = if ($win11) { ' xmlns:v4="http://schemas.microsoft.com/AssignedAccess/2021/config" xmlns:v5="http://schemas.microsoft.com/AssignedAccess/2022/config"' } else { '' }

$config = @"
<?xml version="1.0" encoding="utf-8"?>
<AssignedAccessConfiguration xmlns="http://schemas.microsoft.com/AssignedAccess/2017/config" xmlns:rs5="http://schemas.microsoft.com/AssignedAccess/201810/config"$win11Namespaces>
  <Profiles>
    <Profile Id="{91C536F2-5F7C-4B25-92DE-87E721995747}">
$profileXml
    </Profile>
  </Profiles>
  <Configs>
    <Config>
      <AutoLogonAccount rs5:DisplayName="Departures FIDS" />
      <DefaultProfile Id="{91C536F2-5F7C-4B25-92DE-87E721995747}" />
    </Config>
  </Configs>
</AssignedAccessConfiguration>
"@

$obj.Configuration = [System.Net.WebUtility]::HtmlEncode($config)
Set-CimInstance -CimInstance $obj

$skipped = @()
foreach ($p in $policies) {
  try {
    # Only create a missing key: New-Item -Force on an existing key wipes its other values.
    if (-not (Test-Path $p.Key)) { New-Item -Path $p.Key -Force | Out-Null }
    New-ItemProperty -Path $p.Key -Name $p.Name -Value $p.Value -PropertyType DWord -Force | Out-Null
  } catch {
    # Tamper Protection refuses Defender policy keys even for SYSTEM; don't let one refusal stop the rest.
    Write-Warning "Couldn't set $($p.Name) in $($p.Key): $($_.Exception.Message)"
    $skipped += $p
  }
}
if ($skipped | Where-Object { $_.Key -like '*Windows Defender*' }) {
  Write-Warning 'Windows Security notifications are still on: Tamper Protection blocks that setting. To set it, turn off Windows Security > Virus & threat protection > Manage settings > Tamper Protection, rerun this script, then turn Tamper Protection back on.'
}
foreach ($p in $retired) {
  Remove-ItemProperty -Path $p.Key -Name $p.Name -ErrorAction SilentlyContinue
}

# Store apps the kiosk doesn't need whose background tasks trigger "blocked" popups. Removed for
# every account and from the image for new accounts. Add more package names here if the
# AppLocker logs point at another one.
$removeApps = @('Microsoft.XboxGamingOverlay')
foreach ($name in $removeApps) {
  try {
    Get-AppxPackage -AllUsers -Name $name | Remove-AppxPackage -AllUsers
    Get-AppxProvisionedPackage -Online | Where-Object DisplayName -eq $name | Remove-AppxProvisionedPackage -Online | Out-Null
    Write-Host "Removed $name (if it was installed)."
  } catch {
    Write-Warning "Couldn't remove $name`: $($_.Exception.Message). Try from an admin PowerShell: Get-AppxPackage -AllUsers $name | Remove-AppxPackage -AllUsers"
  }
}

# Office's feature updater (sdxhelper.exe) starts in the signed-in account, where restricted mode
# blocks it with a popup. Finds nothing if Office isn't installed. An Office update can switch
# the tasks back on; uninstall Office if the PC doesn't need it.
Get-ScheduledTask -TaskPath '\Microsoft\Office\' -TaskName 'Office Feature Updates*' -ErrorAction SilentlyContinue |
  Disable-ScheduledTask | ForEach-Object { Write-Host "Disabled task $($_.TaskName)." }

# Dell's preinstalled helpers (SupportAssist, Dell Update, Trusted Device and the like) are services
# and tasks that start a small program in the signed-in account, where restricted mode blocks it
# with a popup. Matched by install folder, so it finds nothing on a PC that isn't a Dell.
# ponytail: disables every Dell service, not only the ones seen in the AppLocker log; narrow the
# match if the kiosk ever needs one (a Dell dock or display tool, say).
$dell = '\\Program Files( \(x86\))?\\Dell\\'
foreach ($svc in Get-CimInstance Win32_Service | Where-Object PathName -match $dell) {
  try {
    Stop-Service $svc.Name -Force -ErrorAction SilentlyContinue
    Set-Service $svc.Name -StartupType Disabled -ErrorAction Stop
    Write-Host "Disabled service $($svc.DisplayName)."
  } catch {
    Write-Warning "Couldn't disable service $($svc.DisplayName): $($_.Exception.Message). Uninstall it from Settings > Apps instead."
  }
}
Get-ScheduledTask | Where-Object { $_.Actions.Execute -match $dell } |
  Disable-ScheduledTask | ForEach-Object { Write-Host "Disabled task $($_.TaskName)." }

# Restart every night at $RebootHour. Windows Update only restarts on nights an update needs it.
$rebootTime = '{0:00}:00' -f $RebootHour
schtasks.exe /Create /TN $rebootTask /SC DAILY /ST $rebootTime /RU SYSTEM /RL HIGHEST /TR 'shutdown.exe /r /f /t 0' /F | Out-Null
if ($LASTEXITCODE -ne 0) { throw "Couldn't create the '$rebootTask' scheduled task." }
Write-Host "Scheduled task '$rebootTask' restarts the PC daily at $rebootTime."

# Never sleep or blank the screen on AC power; the app also holds the display awake while running.
powercfg /change standby-timeout-ac 0
powercfg /change monitor-timeout-ac 0
powercfg /hibernate off

$policyNote = if ($skipped) { "$($skipped.Count) kiosk setting(s) skipped (see warnings above)" } else { 'Kiosk settings applied' }
$updateNote = if ($NoUpdates) { 'automatic Windows updates are off' } else { "updates restart the PC daily at ${UpdateHour}:00" }
Write-Host "$Mode mode configured to run $AppPath. $policyNote; $updateNote. Restart to apply."
