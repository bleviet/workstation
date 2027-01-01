<#
.SYNOPSIS
    Shows GUI apps of a server on this PC whenever you ssh to it, with Xpra.

.DESCRIPTION
    Installs xpra-attach into %USERPROFILE%\.local\bin, for ssh on Windows (terminal,
    VS Code Remote-SSH) and in WSL. Prints the lines that turn it on for a server in
    your ssh config; it does not change that file. No administrator rights needed.
    Safe to run again. See docs/provisioning/xpra-remote-gui.md.

.PARAMETER Xpra
    Folder with Xpra.exe. Only needed for the portable ZIP.

.EXAMPLE
    .\scripts\setup-xpra-attach.ps1

.EXAMPLE
    .\scripts\setup-xpra-attach.ps1 -Xpra C:\Tools\Xpra-Light-x86_64_7.0.3-r0
#>
param(
    [string]$Xpra
)

$ErrorActionPreference = "Stop"

if ($Xpra) {
    $exe = Join-Path (Resolve-Path $Xpra).ProviderPath "Xpra.exe"
    if (-not (Test-Path $exe)) { throw "No Xpra.exe in $Xpra" }
    [Environment]::SetEnvironmentVariable("XPRA_EXE", $exe, "User")
} else {
    $exe = [Environment]::GetEnvironmentVariable("XPRA_EXE", "User")
    if (-not $exe) { $exe = "$env:ProgramFiles\Xpra\Xpra.exe" }
    if (-not (Test-Path $exe)) { throw "$exe not found. Install Xpra, or name the folder of the portable ZIP with -Xpra." }
}

$bin = Join-Path $env:USERPROFILE ".local\bin"
New-Item -ItemType Directory -Force $bin | Out-Null
Copy-Item "$PSScriptRoot\xpra-attach\*" $bin -Force
Write-Host "Installed xpra-attach to $bin, for $exe"

# Read and write the raw value, so that entries like %USERPROFILE%\bin stay as they are.
$key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey("Environment", $true)
$path = [string]$key.GetValue("Path", "", "DoNotExpandEnvironmentNames")
if (($env:PATH -split ";").TrimEnd("\") -notcontains $bin) {
    $key.SetValue("Path", ($path.TrimEnd(";") + ";$bin").TrimStart(";"), "ExpandString")
    # Setting any variable this way tells running programs that the PATH changed
    [Environment]::SetEnvironmentVariable("XPRA_ATTACH_SETUP", $null, "User")
    Write-Host "Added it to your PATH. Open new terminals and restart VS Code."
}

Write-Host @"

Add this to the ssh config, above other entries for the same server. Use the config
of WSL for ssh in WSL, and $env:USERPROFILE\.ssh\config for Windows and VS Code:

Host my-server
  PermitLocalCommand yes
  LocalCommand xpra-attach %r@%n:%p %h
"@
