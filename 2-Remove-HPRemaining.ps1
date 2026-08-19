<#
.SYNOPSIS
    Removes the remaining HP components left after HP Wolf Security's core
    3 pieces (Console, Wolf Security, Security Update Service) are gone.
    Targets: Connection Optimizer, Documentation, Notifications, Sure
    Recover, Sure Run Module.

.DESCRIPTION
    Reads each app's real uninstall command from the registry (same
    command Windows uses when you click "Uninstall") rather than assuming
    everything is a standard MSI - this is what actually worked for
    Documentation and Connection Optimizer previously. No reboots needed
    for any of these.

.EXAMPLE
    .\Remove-HPRemaining.ps1
#>

$ErrorActionPreference = 'SilentlyContinue'
$logPath = "C:\install\HP_Remaining_Removal_$(Get-Date -Format 'yyyyMMdd_HHmmss').log"

function Write-Log {
    param([string]$Message)
    $line = "[$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')] $Message"
    Write-Host $line
    Add-Content -Path $logPath -Value $line
}

function Split-CommandLine {
    param([string]$CommandLine)
    if ($CommandLine -match '^\s*"([^"]+)"\s*(.*)$') {
        return @{ Exe = $Matches[1]; Args = $Matches[2] }
    } elseif ($CommandLine -match '^\s*(\S+)\s*(.*)$') {
        return @{ Exe = $Matches[1]; Args = $Matches[2] }
    } else {
        return @{ Exe = $CommandLine; Args = "" }
    }
}

function Uninstall-ByName {
    param([string]$DisplayName)

    $uninstallKeys = @(
        "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*",
        "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*"
    )
    $match = Get-ItemProperty $uninstallKeys -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -eq $DisplayName }

    if (-not $match) {
        Write-Log "$DisplayName not found - already removed or never installed."
        return
    }

    foreach ($m in $match) {
        $cmdLine = if ($m.QuietUninstallString) { $m.QuietUninstallString } else { $m.UninstallString }
        Write-Log "Found $DisplayName - uninstall command: $cmdLine"

        $parts = Split-CommandLine -CommandLine $cmdLine
        $exe = $parts.Exe
        $argsStr = $parts.Args

        if ($exe -match 'msiexec' -or $argsStr -match '/I\{|/X\{') {
            if ($argsStr -notmatch '/qn') { $argsStr = "$argsStr /qn /norestart" }
            Write-Log "Running (MSI): $exe $argsStr"
            Start-Process $exe -ArgumentList $argsStr -Wait -NoNewWindow -ErrorAction SilentlyContinue
        }
        elseif ($exe -match 'cmd(\.exe)?$' -or $cmdLine -match '\.cmd"?$') {
            Write-Log "Running (batch): $cmdLine"
            cmd.exe /c $cmdLine
        }
        else {
            # InstallShield or other native uninstallers - run exactly as
            # registered, minimized rather than hidden, since forcing a
            # silent flag caused this to fail previously.
            Write-Log "Running (native): $exe $argsStr"
            Start-Process $exe -ArgumentList $argsStr -Wait -WindowStyle Minimized -ErrorAction SilentlyContinue
        }

        Write-Log "Uninstall attempt finished for $DisplayName"
    }
}

Write-Log "=== Removing remaining HP components ==="

$targets = @(
    "HP Connection Optimizer",
    "HP Documentation",
    "HP Notifications",
    "HP Sure Recover",
    "HP Sure Run Module"
)

foreach ($name in $targets) {
    Uninstall-ByName $name
}

# Final check
Start-Sleep -Seconds 3
$remaining = Get-ItemProperty @(
    "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*",
    "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*"
) -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -in $targets }

if ($remaining) {
    Write-Log "Still present after run:"
    $remaining | ForEach-Object { Write-Log "  - $($_.DisplayName)" }
} else {
    Write-Log "All targeted components removed successfully."
}

Write-Log "=== Done. Reboot recommended, then check Programs and Features. ==="
Write-Log "Log saved to: $logPath"
