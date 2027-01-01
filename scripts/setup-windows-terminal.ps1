<#
.SYNOPSIS
    Makes Windows Terminal follow the Windows light/dark switch, with the colors of this repo.

.DESCRIPTION
    Adds the color schemes "GitHub Light Default" and "GitHub Dark Dimmed" to settings.json
    and makes them the default for all profiles, also WSL. Windows Terminal reloads the
    file by itself. Safe to run again, no administrator rights needed.

    The old file is kept next to it as settings.json.<time>.bak; comments in it are
    not carried over. Profiles with a color scheme of their own keep it.

.EXAMPLE
    .\scripts\setup-windows-terminal.ps1
#>

$ErrorActionPreference = "Stop"

# The palettes Ghostty uses. The Windows Terminal files of github.com/mbadolato/iTerm2-Color-Schemes
# have other grays. Selection: GitHub's VS Code theme.
$Schemes = @'
[
  {
    "name": "GitHub Light Default",
    "background": "#ffffff", "foreground": "#1f2328",
    "cursorColor": "#0969da", "selectionBackground": "#bbdfff",
    "black": "#24292f", "red": "#cf222e", "green": "#116329", "yellow": "#4d2d00",
    "blue": "#0969da", "purple": "#8250df", "cyan": "#1b7c83", "white": "#6e7781",
    "brightBlack": "#57606a", "brightRed": "#a40e26", "brightGreen": "#1a7f37", "brightYellow": "#633c01",
    "brightBlue": "#218bff", "brightPurple": "#a475f9", "brightCyan": "#3192aa", "brightWhite": "#8c959f"
  },
  {
    "name": "GitHub Dark Dimmed",
    "background": "#22272e", "foreground": "#adbac7",
    "cursorColor": "#539bf5", "selectionBackground": "#2e4d78",
    "black": "#545d68", "red": "#f47067", "green": "#57ab5a", "yellow": "#c69026",
    "blue": "#539bf5", "purple": "#b083f0", "cyan": "#39c5cf", "white": "#909dab",
    "brightBlack": "#636e7b", "brightRed": "#ff938a", "brightGreen": "#6bc46d", "brightYellow": "#daaa3f",
    "brightBlue": "#6cb6ff", "brightPurple": "#dcbdfb", "brightCyan": "#56d4dd", "brightWhite": "#cdd9e5"
  }
]
'@ | ConvertFrom-Json

# Windows PowerShell cannot read JSON with comments or trailing commas.
function ConvertFrom-Jsonc([string]$Text) {
    $string = '("(?:[^"\\]|\\.)*")'
    $Text = $Text -replace "$string|//[^\r\n]*|/\*[\s\S]*?\*/", '$1'
    $Text = $Text -replace "$string|,(?=\s*[\]}])", '$1'
    $Text | ConvertFrom-Json
}

function Set-Property($Object, [string]$Name, $Value) {
    if ($Object.PSObject.Properties[$Name]) { $Object.$Name = $Value }
    else { $Object | Add-Member -NotePropertyName $Name -NotePropertyValue $Value }
}

$files = @(
    "Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json"         # Microsoft Store, Windows 11
    "Packages\Microsoft.WindowsTerminalPreview_8wekyb3d8bbwe\LocalState\settings.json"  # Preview
    "Microsoft\Windows Terminal\settings.json"                                          # Scoop, Chocolatey, zip
) | ForEach-Object { Join-Path $env:LOCALAPPDATA $_ } | Where-Object { Test-Path $_ }

if (-not $files) { throw "No settings.json found. Start Windows Terminal once, then run this script again." }

foreach ($file in $files) {
    $old = [IO.File]::ReadAllText($file)
    $settings = ConvertFrom-Jsonc $old
    if (-not $settings) { $settings = [pscustomobject]@{} }

    if (-not $settings.profiles) { Set-Property $settings "profiles" ([pscustomobject]@{ list = @() }) }
    if ($settings.profiles -is [array]) { Set-Property $settings "profiles" ([pscustomobject]@{ list = $settings.profiles }) }
    if (-not $settings.profiles.defaults) { Set-Property $settings.profiles "defaults" ([pscustomobject]@{}) }
    Set-Property $settings.profiles.defaults "colorScheme" ([pscustomobject]@{ light = $Schemes[0].name; dark = $Schemes[1].name })

    $others = @($settings.schemes | Where-Object { $_ -and $_.name -notin $Schemes.name })
    Set-Property $settings "schemes" ([object[]]($others + $Schemes))

    # A fixed app theme would also fix the color scheme; "system" is the default.
    if ($settings.theme -in "dark", "light") { Set-Property $settings "theme" "system" }

    $own = @($settings.profiles.list | Where-Object { $_.colorScheme } | ForEach-Object { $_.name })
    if ($own) { Write-Host "Keep their own color scheme: $($own -join ', ')" -ForegroundColor Yellow }

    $new = $settings | ConvertTo-Json -Depth 32
    if ($new -eq $old) {
        Write-Host "Nothing to do: $file" -ForegroundColor Green
        continue
    }
    # Some versions of Windows PowerShell write a list as an object; never save that.
    $check = $new | ConvertFrom-Json
    if ($check.schemes -isnot [array] -or ($settings.profiles.list -is [array] -and $check.profiles.list -isnot [array])) {
        throw "Could not convert the settings, nothing was changed: $file"
    }
    Copy-Item $file "$file.$(Get-Date -Format 'yyyyMMdd-HHmmss').bak"
    [IO.File]::WriteAllText($file, $new)
    Write-Host "Done: $file" -ForegroundColor Green
}
