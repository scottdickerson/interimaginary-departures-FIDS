# Kiosk install guide (Windows 11)

How to put the departures board on a PC and lock the PC down so visitors only ever see the board.

The board is two programs, and both must be installed on the PC:

| Program | What it does | How it starts |
|---|---|---|
| **Departures FIDS** (Electron app, this repository) | Shows the departures board fullscreen | Windows starts it when the kiosk account signs in |
| **Flights API** (`node server.js`, the `interimaginary-departures-api` repository) | Serves the flight list on port 8080 | A scheduled task starts it at boot, under the admin account |

Without the Flights API the board opens but shows no flights.

> **Not yet proven on Windows.** The app and the scripts were checked on a Mac only: the app was run in a window, and the scripts were copied from the ticket kiosk repository with the app name changed. The scripts also still work on Windows 10 (Pro, Enterprise or Education, 1809 or later); there, add `-NoUpdates` in step 6.

## 1. Check the PC

Open PowerShell and run:

```powershell
Get-ComputerInfo | select WindowsProductName, WindowsVersion, OsBuildNumber
```

`OsBuildNumber` should be 22000 or higher (Windows 11).

You also need on the PC:

- An administrator account (called `admin` below).
- [Node.js](https://nodejs.org/), for the Flights API. The scheduled task expects it at `C:\Program Files\nodejs\node.exe`.
- [Git](https://git-scm.com/) and [Yarn](https://classic.yarnpkg.com/), to fetch and install the Flights API.
- [PsExec](https://learn.microsoft.com/sysinternals/downloads/psexec) from Microsoft Sysinternals, for step 6.

## 2. Get the repositories and install the Flights API

As `admin`, in PowerShell:

```powershell
mkdir -Force C:\Users\admin\Documents\GitHub
cd C:\Users\admin\Documents\GitHub
git clone https://github.com/scottdickerson/interimaginary-departures-FIDS.git
git clone https://github.com/scottdickerson/interimaginary-departures-api.git
cd interimaginary-departures-api
yarn install
```

This repository (`interimaginary-departures-FIDS`) is cloned too because steps 5 to 7 use its scheduled task file and its scripts; it needs no `yarn install` on this PC. The scheduled task in step 5 expects the API at `C:\Users\admin\Documents\GitHub\interimaginary-departures-api`.

Test it: run `node server.js`, open <http://localhost:8080/flights> in a browser, and check a list of flights appears. Press Ctrl+C to stop it.

## 3. Build the app

On any computer with this repository (Mac or Windows):

```bash
yarn install
```

```bash
yarn dist:win
```

This writes `dist/win-unpacked/` (the app folder) and `dist/Departures FIDS-<version>-win.zip` (the same folder, zipped for copying).

The Flights API address is built into the app. It defaults to `http://127.0.0.1:8080`, which is right when the API runs on the same PC. To use another address, set `REACT_APP_SERVER_API_URL` before building, not afterwards.

## 4. Copy the app to the PC

Copy the contents of `dist/win-unpacked` (or unzip the zip) to:

```
C:\Program Files\Departures FIDS
```

`C:\Program Files\Departures FIDS\Departures FIDS.exe` must exist afterwards. To use another folder, pass `-AppPath` to the script in step 6.

## 5. Set up the scheduled tasks

Open Task Scheduler as `admin`.

| Task (file in this repository) | Do this |
|---|---|
| `Scheduled Task to Start API Server.xml` | Import it from `C:\Users\admin\Documents\GitHub\interimaginary-departures-FIDS`. It starts `node server.js` at boot. The file names the admin account of the old PC, so in the import window choose **Change User or Group** and pick this PC's `admin`. Windows asks for that account's password when you save. |
| `Scheduled Task to Start UI Server.xml` | Do not import it (disable it if it is there). The Electron app replaces it. |
| `Scheduled Task to Start Gate Monitor Browser.xml` | Do not import it (disable it if it is there). The Electron app replaces it. |

Then test before locking anything down: restart the PC, sign in as `admin`, and open <http://localhost:8080/flights>. It should show the flight list without you starting anything. Double-click `C:\Program Files\Departures FIDS\Departures FIDS.exe` to check the board appears with flights on it. Press Alt+F4 to close it.

## 6. Lock the PC down

1. Open a Command Prompt as administrator and run:

   ```
   PsExec.exe -i -s powershell.exe
   ```

   A new PowerShell window opens, running as the SYSTEM account. The script needs that; an ordinary administrator window is refused.

2. In that new window, run:

   ```powershell
   powershell -ExecutionPolicy Bypass -File C:\Users\admin\Documents\GitHub\interimaginary-departures-FIDS\scripts\setup-kiosk.ps1
   ```

   | Option | Use it when |
   |---|---|
   | (none) | Updates install at 3 AM and the PC restarts every night at 4 AM. |
   | `-RebootHour 5` | The nightly restart should be at another hour (0 to 23). |
   | `-UpdateHour 2` | Updates should install at another hour. Keep it before the restart hour. |
   | `-NoUpdates` | The PC should never update by itself. Run Windows Update by hand from `admin` now and then. |
   | `-AppPath "D:\...\Departures FIDS.exe"` | The app is not in `C:\Program Files\Departures FIDS`. |

3. Restart the PC. Windows creates a kiosk account, signs into it by itself, and starts the app.

Besides locking the PC down, the script does two things worth knowing about:

- **Nightly restart.** It creates a scheduled task named `Kiosk Nightly Reboot` that restarts the PC every day at 4 AM. The kiosk account signs back in and the board starts by itself. To check it, run `schtasks /Query /TN "Kiosk Nightly Reboot" /V /FO LIST` and look at **Next Run Time**.
- **Popup fixes.** In the kiosk account Windows blocks every program except the board and shows a popup each time. The script switches off the programs known to cause this:

    | Program | What the script does |
    | --- | --- |
    | Microsoft Store apps updating themselves | Turns automatic Store updates off. Update them by hand from the Store as `admin`. |
    | Microsoft Edge (`msedge.exe`) | Stops it preloading at sign-in and running in the background. It still opens normally for `admin`. |
    | Office's updater (`sdxhelper.exe`) | Disables the two `Office Feature Updates` scheduled tasks. An Office update can switch them back on; run the script again, or uninstall Office if the PC does not need it. |
    | Dell's preinstalled helpers (SupportAssist, Dell Update, Trusted Device and the like) | Disables every service and scheduled task that runs from `Program Files\Dell`. If the script warns that one could not be disabled, uninstall it in Settings > Apps. |
    | Xbox Game Bar | Uninstalls it. |

    For any other popup, see [Find what causes a "blocked" popup](#find-what-causes-a-blocked-popup).

The comment at the top of [`scripts/setup-kiosk.ps1`](../scripts/setup-kiosk.ps1) lists every Windows setting the script changes.

## 7. Turn off popups in the kiosk account

The kiosk account exists only after the restart in step 6.

1. On the board, press Ctrl+Alt+Del and choose **Lock**. There is no Sign out option: Windows 11 removes it in the kiosk account. (Windows 10 keeps it; there, choose **Sign out** and skip to step 4 after signing in as `admin`.)
2. Sign in as `admin` (bottom-left of the sign-in screen).
3. Open PowerShell as administrator. The kiosk account is still signed in behind the lock, which keeps its settings file locked, so sign it out first. List the sessions:

   ```powershell
   quser
   ```

   Find the kiosk row (normally `kioskUser0`) and note its ID, then:

   ```powershell
   logoff <ID>
   ```

4. In the same window, run:

   ```powershell
   powershell -ExecutionPolicy Bypass -File C:\Users\admin\Documents\GitHub\interimaginary-departures-FIDS\scripts\kiosk-user-settings.ps1
   ```

   If it says the kiosk account's folder was not found, run `dir C:\Users`, find the kiosk folder (normally `kioskUser0`), and add `-ProfilePath C:\Users\<that folder>`.

5. Restart the PC.

## 8. Check it works

After the restart, without touching the PC:

- The departures board appears by itself, fullscreen, with no taskbar.
- Flights are listed, and announcements play with sound.

## Day to day

| Task | How |
|---|---|
| **Get out of the kiosk** | Ctrl+Alt+Del, **Lock** (or Win+L), then sign in as `admin`. The board keeps running in the kiosk account behind the lock. |
| **Sign the kiosk account out completely** | As `admin`, in an administrator PowerShell: `quser`, then `logoff <ID>` with the kiosk row's ID. |
| **Get back into the kiosk** | Restart the PC. |
| **Install a new version of the app** | Get out of the kiosk and sign the kiosk account out completely (the two rows above), then replace the contents of `C:\Program Files\Departures FIDS` with the new `dist/win-unpacked`, restart. |
| **Change the flight data** | Sign in as `admin`, update the `interimaginary-departures-api` repository (`git pull`, then `yarn install`), restart. |

## Remove the lockdown

Open the SYSTEM PowerShell window as in step 6, then run:

```powershell
powershell -ExecutionPolicy Bypass -File C:\Users\admin\Documents\GitHub\interimaginary-departures-FIDS\scripts\remove-kiosk.ps1
```

Restart. The PC then boots to the normal sign-in screen. The nightly restart task is deleted. Power settings stay as the script set them, the removed Xbox Game Bar app is not reinstalled, and the disabled Office tasks and Dell services stay disabled.

## Troubleshooting

| Symptom | Likely cause and fix |
|---|---|
| `Run this as SYSTEM` | The script was run from an ordinary admin window. Use the window PsExec opens (step 6). |
| `App not found at ...` | The app is not at `C:\Program Files\Departures FIDS\Departures FIDS.exe`. Redo step 4 or pass `-AppPath`. |
| Board appears but shows no flights | The Flights API is not running. Sign in as `admin` and open <http://localhost:8080/flights>. If it does not load, check the API Server task in Task Scheduler (its **Last Run Result**, and that it runs as this PC's `admin`), and that step 2's `yarn install` was run. |
| "This app has been blocked" popups in the kiosk account | Another program is trying to start in the kiosk account. See [Find what causes a "blocked" popup](#find-what-causes-a-blocked-popup) below. |
| `couldn't load ...NTUSER.DAT` from `kiosk-user-settings.ps1` | The kiosk account is still signed in. Run `quser` and `logoff <ID>` (step 7), then run the script again. If `reg query HKU` lists `KioskSettingsTemp`, run `reg unload HKU\KioskSettingsTemp` first. |
| Board is too big or too small in the kiosk account | Resolution and orientation are shared by every account: set them as `admin` in Settings > System > Display. Scale is per account: set it as `admin` on the same page, then run `kiosk-user-settings.ps1` again as `admin` (step 7), which copies it to the kiosk account. |
| Windows Security notifications still appear | Tamper Protection blocked that setting. The script's warning explains how to set it. |

## Find what causes a "blocked" popup

In the kiosk account Windows only lets the board run. When anything else tries to start there, Windows blocks it and shows a popup over the board. Windows also writes each block to a log, which names the program.

1. Get out of the kiosk and sign in as `admin` (see [Day to day](#day-to-day)).
2. Open an administrator PowerShell and list what was blocked in the last day, most frequent first:

    ```powershell
    Get-WinEvent -FilterHashtable @{LogName='Microsoft-Windows-AppLocker/Packaged app-Execution','Microsoft-Windows-AppLocker/EXE and DLL'; Id=8004,8022; StartTime=(Get-Date).AddDays(-1)} | Group-Object Message | Sort-Object Count -Descending | Format-Table Count,Name -Wrap
    ```

3. To match a popup to its entry by time, list the latest 20 blocks with their times:

    ```powershell
    Get-WinEvent -FilterHashtable @{LogName='Microsoft-Windows-AppLocker/Packaged app-Execution','Microsoft-Windows-AppLocker/EXE and DLL'; Id=8004,8022} -MaxEvents 20 | Format-List TimeCreated,Message
    ```

4. Fix it according to what the entry names:

    | The entry names | Fix |
    | --- | --- |
    | A package, such as `Microsoft.YourPhone` or `MSTeams` | It is a Microsoft Store app. If the PC does not need it, add its name to `$removeApps` in `scripts/setup-kiosk.ps1` and run the script again (step 6). |
    | A path ending in `.exe` | It is an ordinary program, often an updater or a leftover scheduled task such as the old Chrome one. Disable its startup entry or its task in Task Scheduler. |

If PowerShell answers `No events were found`, the popup does not come from this lockdown. Note its exact wording and look for that instead.
