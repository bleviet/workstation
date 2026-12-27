<#
.SYNOPSIS
    Makes Caps Lock act as Left Ctrl on Windows, for all users and keyboards.

.DESCRIPTION
    Adds one entry to the "Scancode Map" registry value (HKLM), which the Windows
    keyboard driver reads at boot. No extra software; also covers the login screen,
    WSL and VMs. Other entries in the value are kept. Safe to run again.

    Writing HKLM needs an administrator: from a normal shell the script restarts
    itself elevated (UAC prompt). Restart Windows afterwards.

.PARAMETER Remove
    Give Caps Lock its normal function back.

.EXAMPLE
    .\scripts\remap-caps-lock.ps1

.EXAMPLE
    .\scripts\remap-caps-lock.ps1 -Remove
#>
param(
    [switch]$Remove
)

$ErrorActionPreference = "Stop"

$KeyPath = "HKLM:\SYSTEM\CurrentControlSet\Control\Keyboard Layout"
$ValueName = "Scancode Map"
$CapsLock = 0x3A
$LeftCtrl = 0x1D

# Format: 8 zero bytes, entry count (uint32, includes the terminator), then per
# entry the scancode to send and the key pressed (uint16 each), then 4 zero bytes.
function ConvertFrom-ScancodeMap([byte[]]$Bytes) {
    if (-not $Bytes -or $Bytes.Length -lt 16) { return }
    $count = [BitConverter]::ToUInt32($Bytes, 8)
    for ($i = 0; $i -lt $count - 1; $i++) {
        $offset = 12 + 4 * $i
        if ($offset + 4 -gt $Bytes.Length) { break }
        [pscustomobject]@{
            Send    = [BitConverter]::ToUInt16($Bytes, $offset)
            Pressed = [BitConverter]::ToUInt16($Bytes, $offset + 2)
        }
    }
}

function ConvertTo-ScancodeMap([object[]]$Entries) {
    $bytes = [byte[]]::new(8) + [BitConverter]::GetBytes([uint32]($Entries.Count + 1))
    foreach ($e in $Entries) {
        $bytes += [BitConverter]::GetBytes([uint16]$e.Send) + [BitConverter]::GetBytes([uint16]$e.Pressed)
    }
    [byte[]]($bytes + [byte[]]::new(4))
}

function Get-Entries {
    @(ConvertFrom-ScancodeMap (Get-ItemProperty -Path $KeyPath).$ValueName)
}

function Test-Done {
    $caps = @(Get-Entries | Where-Object { $_.Pressed -eq $CapsLock })
    if ($Remove) { return $caps.Count -eq 0 }
    $caps.Count -eq 1 -and $caps[0].Send -eq $LeftCtrl
}

if (Test-Done) {
    Write-Host "Nothing to do: the registry already has this setting. If Caps Lock does not follow it yet, restart Windows." -ForegroundColor Green
    exit 0
}

$principal = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
if ($principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    $entries = @(Get-Entries | Where-Object { $_.Pressed -ne $CapsLock })
    if (-not $Remove) { $entries += [pscustomobject]@{ Send = $LeftCtrl; Pressed = $CapsLock } }
    if ($entries.Count -eq 0) {
        Remove-ItemProperty -Path $KeyPath -Name $ValueName
    } else {
        [byte[]]$map = ConvertTo-ScancodeMap $entries
        New-ItemProperty -Path $KeyPath -Name $ValueName -PropertyType Binary -Value $map -Force | Out-Null
    }
} else {
    Write-Host "Administrator rights are needed; confirm the UAC prompt..." -ForegroundColor Cyan
    $arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
    if ($Remove) { $arguments += " -Remove" }
    Start-Process -FilePath powershell.exe -Verb RunAs -Wait -ArgumentList $arguments
}

if (-not (Test-Done)) { throw "The key mapping was not written." }
Write-Host "Done. Restart Windows for the change to take effect." -ForegroundColor Green
