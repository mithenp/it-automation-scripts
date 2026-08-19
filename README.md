# HP Bloatware / Wolf Security Removal

Two-script process for stripping HP Wolf Security and general HP bloatware
off client laptops. Tested and confirmed working on HP machines with the
full HP Wolf stack pre-installed.

## Run order

1. **`1-Auto-Remove-HPWolf.ps1`** — removes HP Wolf Security, HP Wolf
   Security - Console, and HP Security Update Service.
2. **`2-Remove-HPRemaining.ps1`** — removes HP Connection Optimizer, HP
   Documentation, HP Notifications, HP Sure Recover, HP Sure Run Module.

Run script 1 first, confirm Wolf Security is gone in Programs and Features,
then run script 2. Don't combine them into one script — script 1 needs
multiple reboots between steps (see "Why two scripts" below) and script 2
doesn't, so keeping them separate makes it obvious which stage failed if
something goes wrong on a different machine.

## How to run (each script)

```powershell
mkdir C:\install -Force
cd C:\install
Set-ExecutionPolicy RemoteSigned -Scope Process -Force
Unblock-File -Path C:\install\<script-name>.ps1
.\<script-name>.ps1
```

- `mkdir C:\install -Force` creates the folder if it doesn't exist yet, and
  does nothing (no error) if it already does — put the downloaded `.ps1`
  files in there before running. The scripts will technically create this
  folder themselves for their log files if it's missing, but it needs to
  exist first for the `.ps1` files themselves to be there to run.

- `Set-ExecutionPolicy ... -Scope Process` only applies to that one
  PowerShell window — you'll need to run it again each time you open a new
  session. Adding `-Force` skips the Y/A confirmation prompt.
- `Unblock-File` is needed because Windows flags downloaded scripts —
  without this you'll get a "cannot be loaded" / "not digitally signed"
  error even with the right execution policy.

## Script 1 behaviour — expect reboots

HP Wolf Security's components lock each other during uninstall, so
removing them all in one pass without a genuine reboot in between tends to
leave some behind. `1-Auto-Remove-HPWolf.ps1` handles this automatically:

- It uninstalls one component, then sets a Windows "RunOnce" registry
  entry so it re-launches itself automatically after the next reboot and
  continues to the next stage.
- **The machine will reboot itself 3 times**, a few minutes apart, without
  asking for confirmation. Make sure nothing unsaved is open first.
- **You will likely need to manually sign back in after each automatic
  reboot** for it to continue — it doesn't run at the lock screen.
- If the PowerShell window looks frozen/blank after launching it, press
  **Enter** once — this has been needed to kick it into starting.
- **It sometimes needs to be run twice** to fully clear everything — this
  is normal, just re-run it and check Programs and Features again.

Progress log: `C:\install\HPWolf_AutoRemoval.log`

## Script 2 behaviour — single pass, no reboot needed

These components don't have Wolf's self-protection locking, so a single
pass works. The script reads each app's **actual uninstall command
straight from the registry** (the same command Windows runs when you
click "Uninstall" in Programs and Features) rather than assuming
everything is a standard MSI package — this matters because:

- **HP Documentation** uninstalls via a batch file
  (`Doc_Uninstall.cmd`), not an MSI.
- **HP Connection Optimizer** uninstalls via an InstallShield `setup.exe`
  — forcing a silent `-s` flag on this one causes it to fail silently, so
  the script runs it minimized (visible-ish) instead of hidden.

Progress log: `C:\install\HP_Remaining_Removal_<timestamp>.log`

## Verifying it worked

Open **Control Panel → Programs and Features** and confirm no HP-Wolf or
HP-utility entries remain. Note: this list sometimes doesn't refresh live
— close and reopen the window (or click the refresh icon) rather than
trusting an already-open window.

To check from PowerShell instead:
```powershell
Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*", "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*" -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -like "*HP*" } | Select-Object DisplayName
```

## Known limitations

- Component names/GUIDs may differ slightly on other HP models/years —
  if something's still left behind on a different laptop, pull its real
  `UninstallString` from the registry (see command above, add
  `, UninstallString` to the Select-Object) and adjust the target list.
- Not tested on HP desktops, only laptops so far.
