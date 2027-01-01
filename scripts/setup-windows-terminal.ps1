<#
.SYNOPSIS
    Gives Windows Terminal the font and colors of this repo. The colors follow the Windows
    light/dark switch.

.DESCRIPTION
    Installs JetBrainsMono Nerd Font for your user if it is missing (downloads about 130 MB).
    Adds the color schemes "GitHub Light Default" and "GitHub Dark Dimmed" to settings.json.
    Makes the font and the colors the default for all profiles, also WSL. Windows Terminal
    reloads the file by itself. Safe to run again, no administrator rights needed.

    The old file is kept next to it as settings.json.<time>.bak; comments in it are
    not carried over. Profiles with a font or color scheme of their own keep it.

.EXAMPLE
    .\scripts\setup-windows-terminal.ps1
#>

$ErrorActionPreference = "Stop"

$Font = "JetBrainsMono Nerd Font"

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

function Install-Font {
    Add-Type -AssemblyName System.Drawing, System.IO.Compression.FileSystem
    # Older Windows interfaces know it by its short name.
    if ([Drawing.FontFamily]::Families.Name -match "^($Font|JetBrainsMono NF)$") { return }

    Write-Host "Downloading $Font (about 130 MB)..."
    $download = Join-Path $env:TEMP "JetBrainsMono-$PID.zip"
    $folder = Join-Path $env:LOCALAPPDATA "Microsoft\Windows\Fonts"
    $key = "HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Fonts"
    $gdi = Add-Type -PassThru -Namespace Win32 -Name Gdi -MemberDefinition @'
[DllImport("gdi32.dll", CharSet = CharSet.Unicode)] public static extern int AddFontResource(string file);
'@
    try {
        $ProgressPreference = "SilentlyContinue" # the progress bar makes the download much slower
        Invoke-WebRequest -UseBasicParsing -OutFile $download `
            -Uri "https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.zip"
        New-Item -ItemType Directory -Force $folder | Out-Null
        if (-not (Test-Path $key)) { New-Item -Force $key | Out-Null }

        $zip = [IO.Compression.ZipFile]::OpenRead($download)
        # Not the variants in the same zip: NerdFontMono, NerdFontPropo and NL.
        $entries = @($zip.Entries | Where-Object { $_.Name -like "JetBrainsMonoNerdFont-*.ttf" })
        if (-not $entries) { throw "no font files in the download" }
        foreach ($entry in $entries) {
            $file = Join-Path $folder $entry.Name
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $file, $true)
            Set-ItemProperty $key "$($entry.Name -replace '\.ttf$') (TrueType)" $file
            $gdi::AddFontResource($file) | Out-Null # usable now, without signing out
        }
    }
    finally {
        if ($zip) { $zip.Dispose() }
        Remove-Item $download -ErrorAction SilentlyContinue
    }
}

$files = @(
    "Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json"         # Microsoft Store, Windows 11
    "Packages\Microsoft.WindowsTerminalPreview_8wekyb3d8bbwe\LocalState\settings.json"  # Preview
    "Microsoft\Windows Terminal\settings.json"                                          # Scoop, Chocolatey, zip
) | ForEach-Object { Join-Path $env:LOCALAPPDATA $_ } | Where-Object { Test-Path $_ }

if (-not $files) { throw "No settings.json found. Start Windows Terminal once, then run this script again." }

try { Install-Font }
catch {
    Write-Warning "Could not install $Font, so the font stays as it is: $_"
    $Font = $null
}

foreach ($file in $files) {
    $old = [IO.File]::ReadAllText($file)
    $settings = ConvertFrom-Jsonc $old
    if (-not $settings) { $settings = [pscustomobject]@{} }

    if (-not $settings.profiles) { Set-Property $settings "profiles" ([pscustomobject]@{ list = @() }) }
    if ($settings.profiles -is [array]) { Set-Property $settings "profiles" ([pscustomobject]@{ list = $settings.profiles }) }
    if (-not $settings.profiles.defaults) { Set-Property $settings.profiles "defaults" ([pscustomobject]@{}) }
    $defaults = $settings.profiles.defaults
    Set-Property $defaults "colorScheme" ([pscustomobject]@{ light = $Schemes[0].name; dark = $Schemes[1].name })
    if ($Font) {
        if (-not $defaults.font) { Set-Property $defaults "font" ([pscustomobject]@{}) }
        Set-Property $defaults.font "face" $Font
    }

    $others = @($settings.schemes | Where-Object { $_ -and $_.name -notin $Schemes.name })
    Set-Property $settings "schemes" ([object[]]($others + $Schemes))

    # A fixed app theme would also fix the color scheme; "system" is the default.
    if ($settings.theme -in "dark", "light") { Set-Property $settings "theme" "system" }

    $own = @($settings.profiles.list | Where-Object { $_.colorScheme -or $_.font.face } | ForEach-Object { $_.name })
    if ($own) { Write-Host "Keep their own font or color scheme: $($own -join ', ')" -ForegroundColor Yellow }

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
