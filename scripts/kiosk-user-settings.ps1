<#
Turns off per-account popups for the kiosk account: app notifications (including the
Windows Backup reminder), the notification panel, "Let's finish setting up your device",
the welcome screen after updates, tips and suggestions, the search box, and OneDrive starting
at sign-in. Also turns off three- and four-finger touch gestures (Windows 11 only; no effect on
Windows 10), shows the taskbar on the main display only, and copies the display scale (the Scale
dropdown in Settings > System > Display) from the account that runs this script.

These are per-account settings, so they're written into the kiosk account's registry file
and into the Default profile (the template for new accounts, in case the kiosk account is
ever recreated).

Run from an admin PowerShell (SYSTEM also works) with the kiosk account SIGNED OUT, since its
registry file is locked while it's signed in. Locking or switching user is not enough, and on
Windows 11 the kiosk account has no Sign out option (Windows 10 has one: Ctrl+Alt+Del > Sign
out). Without it, from the admin account run "quser", then "logoff <ID>" with the kiosk
session's ID. Then:
  powershell -ExecutionPolicy Bypass -File <repo>\scripts\kiosk-user-settings.ps1
The kiosk account exists after it has signed in once (after setup-kiosk.ps1 and a restart).
Pass -ProfilePath if its folder isn't C:\Users\kioskUser0 (check with: dir C:\Users).
#>
param(
  [string]$ProfilePath = 'C:\Users\kioskUser0'
)
$ErrorActionPreference = 'Stop'

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) { throw 'Run this from an administrator PowerShell.' }

# Relative to the account's HKEY_CURRENT_USER.
$settings = @(
  @{ Key = 'Software\Policies\Microsoft\Windows\CurrentVersion\PushNotifications'; Name = 'NoToastApplicationNotification'; Value = 1 }
  @{ Key = 'Software\Policies\Microsoft\Windows\Explorer'; Name = 'DisableNotificationCenter'; Value = 1 }
  @{ Key = 'Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement'; Name = 'ScoobeSystemSettingEnabled'; Value = 0 }
  @{ Key = 'Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name = 'SubscribedContent-310093Enabled'; Value = 0 }
  @{ Key = 'Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name = 'SubscribedContent-338389Enabled'; Value = 0 }
  # Hide the search box (0 = hidden). Search stays available to admin accounts.
  @{ Key = 'Software\Microsoft\Windows\CurrentVersion\Search'; Name = 'SearchboxTaskbarMode'; Value = 0 }
  # Three- and four-finger touch gestures off (three-finger swipe down minimizes the kiosk).
  # Community-reported value, not documented by Microsoft; if it has no effect, see README.
  @{ Key = 'Control Panel\Desktop'; Name = 'TouchGestureSetting'; Value = 0 }
  # Taskbar on the main display only, so a swipe up on the touchscreen has no taskbar to show.
  # The touchscreen must not be the main display (Settings > System > Display).
  @{ Key = 'Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name = 'MMTaskbarEnabled'; Value = 0 }
)

function Set-AccountSettings([string]$HiveFile, [string]$Label) {
  if (-not (Test-Path $HiveFile)) {
    Write-Warning "$Label`: $HiveFile not found, skipped."
    return
  }
  $mount = 'HKU\KioskSettingsTemp'
  reg.exe load $mount $HiveFile | Out-Null
  if ($LASTEXITCODE -ne 0) {
    throw "$Label`: couldn't load $HiveFile. The account is probably still signed in (locking or switching user does not sign it out): run 'quser', then 'logoff <ID>' with its session ID, and run this again. If 'reg query HKU' lists KioskSettingsTemp, run 'reg unload HKU\KioskSettingsTemp' first."
  }
  try {
    foreach ($s in $settings) {
      reg.exe add "$mount\$($s.Key)" /v $s.Name /t REG_DWORD /d $s.Value /f | Out-Null
      if ($LASTEXITCODE -ne 0) { throw "$Label`: couldn't set $($s.Name)." }
    }

    # Display scale: copy the Scale dropdown choice (Settings > System > Display) of the account
    # running this script. Scale is per account and the kiosk account can't open Settings.
    # Windows stores it per monitor, as steps from that monitor's recommended scale, so copying
    # gives the same scale on the same monitor. No key means the dropdown was never changed.
    $scale = 'Control Panel\Desktop\PerMonitorSettings'
    if (Test-Path "HKCU:\$scale") {
      reg.exe copy "HKCU\$scale" "$mount\$scale" /s /f | Out-Null
      if ($LASTEXITCODE -ne 0) { throw "$Label`: couldn't copy the display scale." }
      Write-Host "$Label`: display scale copied from $env:USERNAME."
    } else {
      Write-Warning "$Label`: $env:USERNAME has no saved display scale, so none was copied. Set Scale in Settings > System > Display as the admin (pick another value, then the one you want), and run this again from that account (not as SYSTEM)."
    }

    # Remove OneDrive from the account's startup entries (the name varies: OneDrive, OneDriveSetup).
    $run = "Registry::HKEY_USERS\KioskSettingsTemp\Software\Microsoft\Windows\CurrentVersion\Run"
    if (Test-Path $run) {
      $item = Get-Item $run
      foreach ($name in ($item.GetValueNames() | Where-Object { $_ -like '*OneDrive*' })) {
        Remove-ItemProperty -Path $run -Name $name
        Write-Host "$Label`: removed startup entry '$name'."
      }
      $item.Close()
    }
    Write-Host "$Label`: popup settings applied."
  } finally {
    # Release PowerShell's handles on the hive, or reg unload fails with "Access is denied".
    [gc]::Collect()
    [gc]::WaitForPendingFinalizers()
    reg.exe unload $mount | Out-Null
    if ($LASTEXITCODE -ne 0) {
      Write-Warning "$Label`: couldn't unload $mount. Restart the PC before signing into that account."
    }
  }
}

Set-AccountSettings (Join-Path $ProfilePath 'NTUSER.DAT') 'Kiosk account'
Set-AccountSettings 'C:\Users\Default\NTUSER.DAT' 'Default profile'
Write-Host 'Done. Restart to apply.'
