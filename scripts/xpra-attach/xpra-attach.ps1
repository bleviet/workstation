<#
.SYNOPSIS
    Attaches the Xpra client to a server's session, unless it already is.

.DESCRIPTION
    Called by xpra-attach (WSL) and xpra-attach.cmd (Windows), which ssh runs after
    each login. The client stays when that ssh ends, so open GUI apps stay visible.
    Logs: %LOCALAPPDATA%\Xpra\Xpra.log (client), %LOCALAPPDATA%\xpra-attach (this script).

.PARAMETER Target
    user@host:port, with the host as you typed it, so that its ssh settings apply.

.PARAMETER Address
    The host's real name or address. Tells when two names mean the same server.

.PARAMETER Display
    Number of the Xpra session on the server.

.PARAMETER Wsl
    Use the ssh of this WSL distribution instead of Windows' own.

.PARAMETER Agent
    Socket of the ssh agent in WSL.
#>
param(
    [Parameter(Mandatory)][string]$Target,
    [Parameter(Mandatory)][string]$Address,
    [int]$Display = 100,
    [string]$Wsl,
    [string]$Agent
)

$ErrorActionPreference = "Stop"

$dir = Join-Path $env:LOCALAPPDATA "xpra-attach"
New-Item -ItemType Directory -Force $dir | Out-Null
$user, $port = ($Target -split "@")[0], ($Target -split ":")[-1]
$name = "$user@$Address-$port-$Display" -replace "[^\w.@-]", "_"
$log = Join-Path $dir "$name.log"
$state = Join-Path $dir "$name.pid"

# Two logins at the same moment must not start two clients.
$mutex = [Threading.Mutex]::new($false, "Local\xpra-attach-$name")
try { if (-not $mutex.WaitOne(10000)) { exit 1 } } catch [Threading.AbandonedMutexException] { }
try {
    if (Test-Path $state) {
        $id, $started = (Get-Content $state) -split " "
        $running = Get-Process -Id $id -ErrorAction SilentlyContinue
        if ($running -and "$($running.StartTime.Ticks)" -eq $started) { exit 0 }
    }

    $xpra = @(
        [Environment]::GetEnvironmentVariable("XPRA_EXE", "User")
        "$env:ProgramFiles\Xpra\Xpra.exe"
    ) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
    if (-not $xpra) { "Xpra.exe not found. Run setup-xpra-attach.ps1 again." | Set-Content $log; exit 1 }

    # Without PermitLocalCommand=no, this login would start the next client.
    $ssh = "-x -T -o PermitLocalCommand=no -o BatchMode=yes -o Compression=no"
    if ($Wsl) {
        $agentVariable = if ($Agent) { "env SSH_AUTH_SOCK=$Agent " }
        $ssh = "C:/Windows/System32/wsl.exe -d $Wsl -e ${agentVariable}ssh $ssh"
    } else {
        $ssh = "C:/Windows/System32/OpenSSH/ssh.exe $ssh"
    }

    $options = "attach ssh://$Target/$Display `"--ssh=$ssh`" --audio=no --printing=no --webcam=no --mdns=no --notifications=no --splash=no"
    # No redirection here: with it, the client would inherit ssh's output and hold it
    # open, and whoever reads that output (VS Code, scripts) would wait for the client.
    $client = Start-Process $xpra $options -PassThru -WorkingDirectory $dir
    "$($client.Id) $($client.StartTime.Ticks)" | Set-Content $state
} catch {
    "$_" | Set-Content $log
    exit 1
} finally {
    $mutex.ReleaseMutex()
}
