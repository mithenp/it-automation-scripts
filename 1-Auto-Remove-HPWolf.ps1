<#
.SYNOPSIS
    Fully automated HP Wolf Security removal - reboots itself between stages
    and continues automatically until everything is removed. No manual steps
    needed after the initial run.

.DESCRIPTION
    Wolf Security's components lock each other during uninstall, which is why
    removing them all in one pass without a reboot in between often leaves
    some behind. This script uses a Windows "RunOnce" registry entry to make
    itself re-launch automatically after each reboot, working through each
    stage until nothing HP-Wolf-related remains, then cleans up after itself.

.EXAMPLE
    .\Auto-Remove-HPWolf.ps1
    Just run this once as Administrator. It will reboot the machine itself
    as needed and finish on its own. Check the log file when it's done.
#>

$ErrorActionPreference = 'SilentlyContinue'
$scriptPath = $MyInvocation.MyCommand.Path
$stageFile  = "C:\install\hpwolf_stage.txt"
$logPath    = "C:\install\HPWolf_AutoRemoval.log"
$runOnceKey = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\RunOnce"

if (-not (Test-Path "C:\install")) { New-Item -ItemType Directory -Path "C:\install" -Force | Out-Null }

function Write-Log {
    param([string]$Message)
    $line = "[$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')] $Message"
    Write-Host $line
    Add-Content -Path $logPath -Value $line
}

function Set-NextRunOnce {
    # Makes Windows automatically re-run this script (elevated) right after next logon/reboot
    $cmd = "powershell.exe -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$scriptPath`""
    New-ItemProperty -Path $runOnceKey -Name "HPWolfAutoRemoval" -Value $cmd -PropertyType String -Force | Out-Null
}

function Uninstall-ByName {
    param([string]$DisplayName)
    $uninstallKeys = @(
        "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*",
        "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*"
    )
    $match = Get-ItemProperty $uninstallKeys -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -eq $DisplayName }
    $didSomething = $false
    foreach ($m in $match) {
        $guid = $m.PSChildName
        Write-Log "Uninstalling $DisplayName (product code $guid)..."
        Start-Process "msiexec.exe" -ArgumentList "/x $guid /qn /norestart" -Wait -NoNewWindow
        $didSomething = $true
    }
    if (-not $didSomething) { Write-Log "$DisplayName not found - already removed." }
    return $didSomething
}

function Stop-WolfServices {
    Get-Service | Where-Object { $_.DisplayName -like "*Wolf*" -or $_.DisplayName -like "*HP Sure*" -or $_.Name -eq "SecurityUpdateService" } | ForEach-Object {
        Write-Log "Stopping service: $($_.DisplayName)"
        Stop-Service -InputObject $_ -Force -ErrorAction SilentlyContinue
    }
}

# ---------------------------------------------------------------------------
# Determine which stage we're on (persisted in a small text file so the
# script knows where it left off after each automatic reboot)
# ---------------------------------------------------------------------------
$stage = 1
if (Test-Path $stageFile) {
    $stage = [int](Get-Content $stageFile -Raw).Trim()
}

Write-Log "=== HP Wolf auto-removal - Stage $stage starting ==="
Stop-WolfServices

switch ($stage) {
    1 {
        Uninstall-ByName "HP Wolf Security - Console"
        "2" | Set-Content $stageFile
        Set-NextRunOnce
        Write-Log "Stage 1 complete. Rebooting to continue automatically..."
        Start-Sleep -Seconds 5
        Restart-Computer -Force
    }
    2 {
        Uninstall-ByName "HP Wolf Security"
        "3" | Set-Content $stageFile
        Set-NextRunOnce
        Write-Log "Stage 2 complete. Rebooting to continue automatically..."
        Start-Sleep -Seconds 5
        Restart-Computer -Force
    }
    3 {
        Uninstall-ByName "HP Security Update Service"
        "4" | Set-Content $stageFile
        Set-NextRunOnce
        Write-Log "Stage 3 complete. Rebooting to continue automatically..."
        Start-Sleep -Seconds 5
        Restart-Computer -Force
    }
    4 {
        Uninstall-ByName "HP System Default Settings"
        Uninstall-ByName "HP Connection Optimizer"

        # Clean up orphaned Defender exclusions
        $exclusionPath = "HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender\Exclusions"
        if (Test-Path $exclusionPath) {
            Write-Log "Removing orphaned Defender exclusion registry key..."
            Remove-Item $exclusionPath -Recurse -Force -ErrorAction SilentlyContinue
        }

        # Final check
        $remaining = Get-ItemProperty @(
            "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*",
            "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*"
        ) -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -like "*Wolf*" -or $_.DisplayName -like "*HP Security Update*" }

        if ($remaining) {
            Write-Log "STILL PRESENT after all stages:"
            $remaining | ForEach-Object { Write-Log "  - $($_.DisplayName)" }
            Write-Log "These components resisted the automated approach - manual/HP-support follow-up needed for these specific items."
        } else {
            Write-Log "All HP Wolf components successfully removed."
        }

        # Clean up the stage file so a re-run starts fresh
        Remove-Item $stageFile -Force -ErrorAction SilentlyContinue
        Write-Log "=== HP Wolf auto-removal complete - all stages finished ==="
        Write-Log "Log saved to: $logPath"
    }
}
