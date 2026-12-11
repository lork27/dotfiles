# Interactive cross-app theme switcher for Windows (PowerShell 5.1 compatible).
# Filters themes to match the current Windows app appearance (light or dark),
# previews changes in real time across Windows Terminal (and Herdr/Claude Code
# via terminal palette), Zed, and VS Code, and keeps light/dark slots independent.
#
#   change-theme                  # interactive picker
#   change-theme <id-or-name>     # apply a theme directly
#   change-theme -List            # list themes for current OS mode
#   change-theme -Current         # print current OS mode and saved themes

param(
    [Parameter(Position = 0)]
    [string] $Theme,
    [switch] $List,
    [switch] $Current
)

$ErrorActionPreference = 'Stop'

$Esc = [char]27
$Bel = [char]7
$ConfigDir = Join-Path $HOME '.config\change-theme'
$StatePath = Join-Path $ConfigDir 'state.json'
$HerdrPath = if ($env:HERDR_CONFIG_PATH) { $env:HERDR_CONFIG_PATH } else { Join-Path $env:APPDATA 'herdr\config.toml' }
$ZedSettingsPath = Join-Path $env:APPDATA 'Zed\settings.json'
$VsCodeSettingsPath = Join-Path $env:APPDATA 'Code\User\settings.json'

function Read-Utf8Text {
    param([string] $Path)
    $t = [System.IO.File]::ReadAllText($Path, [System.Text.Encoding]::UTF8)
    return ($t -replace "`r`n", "`n")
}

function Write-Utf8Text {
    param([string] $Path, [string] $Text)
    $dir = Split-Path -Parent $Path
    if ($dir -and -not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
    }
    [System.IO.File]::WriteAllText($Path, $Text, (New-Object System.Text.UTF8Encoding($false)))
}

function Find-CatalogPath {
    $candidates = @(
        (Join-Path $ConfigDir 'catalog.json'),
        (Join-Path (Split-Path -Parent $PSScriptRoot) 'themes\catalog.json')
    )
    foreach ($p in $candidates) {
        if ($p -and (Test-Path -LiteralPath $p)) { return $p }
    }
    throw 'Could not find themes/catalog.json. Run windows\apply.ps1 first.'
}

function Find-WtSchemeFiles {
    $dirs = @(
        $ConfigDir,
        (Join-Path (Split-Path -Parent $PSScriptRoot) 'themes\windows-terminal')
    )
    $files = @()
    foreach ($d in $dirs) {
        if ($d -and (Test-Path -LiteralPath $d)) {
            $found = Get-ChildItem -LiteralPath $d -Filter '*.schemes.json' -ErrorAction SilentlyContinue
            if ($found) {
                foreach ($f in $found) { $files += $f.FullName }
                break
            }
        }
    }
    return $files
}

function Get-OsAppearance {
    $mode = 'light'
    try {
        $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey(
            'Software\Microsoft\Windows\CurrentVersion\Themes\Personalize')
        if ($key -and $key.GetValue('AppsUseLightTheme') -eq 0) {
            $mode = 'dark'
        }
    }
    catch { }
    return $mode
}

function Find-WindowsTerminalSettings {
    $candidates = @(
        "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json",
        "$env:LOCALAPPDATA\Microsoft\Windows Terminal\settings.json"
    )
    foreach ($c in $candidates) {
        if (Test-Path -LiteralPath $c) { return $c }
    }
    return $null
}

function Strip-Jsonc {
    param([string] $Text)
    $sb = New-Object System.Text.StringBuilder
    $i = 0
    $n = $Text.Length
    $inStr = $false
    while ($i -lt $n) {
        $ch = $Text[$i]
        if ($inStr) {
            [void]$sb.Append($ch)
            if ($ch -eq '\' -and ($i + 1) -lt $n) {
                [void]$sb.Append($Text[$i + 1])
                $i += 2
                continue
            }
            if ($ch -eq '"') { $inStr = $false }
            $i++
            continue
        }
        if ($ch -eq '"') {
            $inStr = $true
            [void]$sb.Append($ch)
            $i++
        }
        elseif ($ch -eq '/' -and ($i + 1) -lt $n -and $Text[$i + 1] -eq '/') {
            $i += 2
            while ($i -lt $n -and $Text[$i] -ne "`n") { $i++ }
        }
        elseif ($ch -eq '/' -and ($i + 1) -lt $n -and $Text[$i + 1] -eq '*') {
            $i += 2
            while (($i + 1) -lt $n -and -not ($Text[$i] -eq '*' -and $Text[$i + 1] -eq '/')) { $i++ }
            $i += 2
        }
        else {
            [void]$sb.Append($ch)
            $i++
        }
    }
    $clean = $sb.ToString()
    return [regex]::Replace($clean, ',(\s*[}\]])', '$1')
}

function Format-JsonClean {
    param($Obj)
    $json = ($Obj | ConvertTo-Json -Depth 12) -replace "`r`n", "`n"
    return $json.Replace('\u003c', '<').Replace('\u003e', '>').Replace('\u0026', '&').Replace('\u0027', '''')
}

function Merge-SchemesByName {
    param([array] $Existing, [array] $Incoming)
    $list = New-Object System.Collections.ArrayList
    foreach ($item in @($Existing)) { [void]$list.Add($item) }
    foreach ($item in @($Incoming)) {
        $idx = -1
        for ($i = 0; $i -lt $list.Count; $i++) {
            if ($list[$i].name -eq $item.name) { $idx = $i; break }
        }
        if ($idx -ge 0) { $list[$idx] = $item } else { [void]$list.Add($item) }
    }
    return , @($list)
}

function Load-SchemeLookup {
    $map = @{}
    foreach ($file in (Find-WtSchemeFiles)) {
        try {
            $parsed = ConvertFrom-Json (Read-Utf8Text $file)
            foreach ($s in @($parsed.schemes)) {
                $map[$s.name] = $s
            }
        }
        catch { }
    }
    return $map
}

function Emit-OscPalette {
    param($Scheme)
    if (-not $Scheme) { return }
    $seq = New-Object System.Text.StringBuilder
    if ($Scheme.foreground) { [void]$seq.Append("$Esc]10;$($Scheme.foreground)$Bel") }
    if ($Scheme.background) { [void]$seq.Append("$Esc]11;$($Scheme.background)$Bel") }
    if ($Scheme.cursorColor) { [void]$seq.Append("$Esc]12;$($Scheme.cursorColor)$Bel") }
    $slots = @(
        'black', 'red', 'green', 'yellow', 'blue', 'purple', 'cyan', 'white',
        'brightBlack', 'brightRed', 'brightGreen', 'brightYellow',
        'brightBlue', 'brightPurple', 'brightCyan', 'brightWhite'
    )
    for ($i = 0; $i -lt $slots.Count; $i++) {
        $prop = $slots[$i]
        if ($Scheme.PSObject.Properties[$prop] -and $Scheme.$prop) {
            [void]$seq.Append("$Esc]4;$i;$($Scheme.$prop)$Bel")
        }
    }
    [Console]::Write($seq.ToString())
}

function Reset-OscPalette {
    [Console]::Write("$Esc]104$Bel$Esc]110$Bel$Esc]111$Bel$Esc]112$Bel")
}

function Update-WindowsTerminal {
    param($ActiveTheme, $SchemeLookup)
    $wtPath = Find-WindowsTerminalSettings
    if (-not $wtPath) { return }
    try {
        $settings = ConvertFrom-Json (Read-Utf8Text $wtPath)
    }
    catch {
        return
    }
    if (-not $settings) { return }

    if (-not $settings.PSObject.Properties['schemes']) {
        Add-Member -InputObject $settings -MemberType NoteProperty -Name schemes -Value @()
    }
    if ($SchemeLookup.ContainsKey($ActiveTheme.windowsTerminal)) {
        $settings.schemes = Merge-SchemesByName $settings.schemes @($SchemeLookup[$ActiveTheme.windowsTerminal])
    }
    if (-not $settings.PSObject.Properties['profiles']) {
        Add-Member -InputObject $settings -MemberType NoteProperty -Name profiles -Value ([pscustomobject]@{})
    }
    if (-not $settings.profiles.PSObject.Properties['defaults']) {
        Add-Member -InputObject $settings.profiles -MemberType NoteProperty -Name defaults -Value ([pscustomobject]@{})
    }
    Add-Member -InputObject $settings.profiles.defaults -MemberType NoteProperty -Name colorScheme -Value $ActiveTheme.windowsTerminal -Force

    Write-Utf8Text $wtPath ((Format-JsonClean $settings) + "`n")
    if ($SchemeLookup.ContainsKey($ActiveTheme.windowsTerminal)) {
        Emit-OscPalette $SchemeLookup[$ActiveTheme.windowsTerminal]
    }
}

function Update-Zed {
    param($LightTheme, $DarkTheme)
    if (-not (Test-Path -LiteralPath $ZedSettingsPath)) { return }
    $raw = Read-Utf8Text $ZedSettingsPath
    $re = [regex]::new('("theme"\s*:\s*\{)([^{}]*)(\})', [System.Text.RegularExpressions.RegexOptions]::Singleline)
    $m = $re.Match($raw)
    if ($m.Success) {
        $body = $m.Groups[2].Value
        $lightJson = ConvertTo-Json $LightTheme.zed
        $darkJson = ConvertTo-Json $DarkTheme.zed
        $body = [regex]::Replace($body, '("mode"\s*:\s*)"[^"]*"', '$1"system"', 1)
        $body = [regex]::Replace($body, '("light"\s*:\s*)"[^"]*"', ('$1' + $lightJson), 1)
        $body = [regex]::Replace($body, '("dark"\s*:\s*)"[^"]*"', ('$1' + $darkJson), 1)
        if ($body.Contains('"light"') -and $body.Contains('"dark"')) {
            $updated = $raw.Substring(0, $m.Groups[2].Index) + $body + $raw.Substring($m.Groups[2].Index + $m.Groups[2].Length)
            if ($updated -ne $raw) {
                Write-Utf8Text $ZedSettingsPath $updated
            }
            return
        }
    }
    try {
        $data = ConvertFrom-Json (Strip-Jsonc $raw)
    }
    catch {
        return
    }
    $themeObj = [pscustomobject]@{
        mode  = 'system'
        light = $LightTheme.zed
        dark  = $DarkTheme.zed
    }
    Add-Member -InputObject $data -MemberType NoteProperty -Name theme -Value $themeObj -Force
    Write-Utf8Text $ZedSettingsPath ((Format-JsonClean $data) + "`n")
}

function Update-VsCode {
    param($LightTheme, $DarkTheme, [string] $OsMode)
    $dir = Split-Path -Parent $VsCodeSettingsPath
    if (-not (Test-Path -LiteralPath $dir)) { return }
    $data = $null
    if (Test-Path -LiteralPath $VsCodeSettingsPath) {
        $raw = Read-Utf8Text $VsCodeSettingsPath
        if ($raw.Trim()) {
            try {
                $data = ConvertFrom-Json (Strip-Jsonc $raw)
            }
            catch {
                return
            }
        }
    }
    if (-not $data) { $data = [pscustomobject]@{} }
    if ($OsMode -eq 'light') { $active = $LightTheme } else { $active = $DarkTheme }
    Add-Member -InputObject $data -MemberType NoteProperty -Name 'window.autoDetectColorScheme' -Value $true -Force
    Add-Member -InputObject $data -MemberType NoteProperty -Name 'workbench.preferredLightColorTheme' -Value $LightTheme.vscode -Force
    Add-Member -InputObject $data -MemberType NoteProperty -Name 'workbench.preferredDarkColorTheme' -Value $DarkTheme.vscode -Force
    Add-Member -InputObject $data -MemberType NoteProperty -Name 'workbench.colorTheme' -Value $active.vscode -Force
    Write-Utf8Text $VsCodeSettingsPath ((Format-JsonClean $data) + "`n")
}

function Write-Herdr([string] $Text) {
    if ((Read-Utf8Text $HerdrPath) -ceq $Text) { return }
    Write-Utf8Text $HerdrPath $Text
    if (Get-Command herdr -ErrorAction SilentlyContinue) {
        try { & herdr server reload-config *> $null } catch { } # Server may be offline.
    }
}

function Update-Herdr($LightTheme, $DarkTheme) {
    if (-not (Test-Path -LiteralPath $HerdrPath -PathType Leaf)) { return }
    $raw = Read-Utf8Text $HerdrPath
    $base = $raw -creplace '(?ms)^# >>> change-theme Herdr\n.*?^# <<< change-theme Herdr\n', ''
    $match = [regex]::Match($base, '(?m)^\[theme\]\n(?:[ \t]*#.*\n)*name = "terminal"\n(?=(?:[ \t]*(?:#.*)?\n)*(?:\[|\Z))')
    if (-not $match.Success -or $base -cmatch '(?m)^[ \t]*\[\s*theme\s*\.') { return }
    $block = @('# >>> change-theme Herdr', 'auto_switch = true', 'light_name = "terminal"', 'dark_name = "terminal"')
    foreach ($entry in @($LightTheme, $DarkTheme)) {
        if (-not $entry.herdr) { continue }
        $block += "[theme.custom.$($entry.appearance)]"
        foreach ($color in $entry.herdr.PSObject.Properties) {
            $block += ('{0} = "{1}"' -f $color.Name, $color.Value)
        }
    }
    if ($block.Count -gt 4) {
        $block += '# <<< change-theme Herdr'
        $base = $base.Insert($match.Index + $match.Length, (($block -join "`n") + "`n"))
    }
    Write-Herdr $base
}

function Apply-Themes {
    param($ById, $State, [string] $OsMode, $SchemeLookup)
    $light = $ById[$State.light]
    $dark = $ById[$State.dark]
    if ($OsMode -eq 'light') { $active = $light } else { $active = $dark }
    Update-WindowsTerminal $active $SchemeLookup
    Update-Herdr $light $dark
    Update-Zed $light $dark
    Update-VsCode $light $dark $OsMode
}

function Load-State {
    param($Catalog, $ById)
    $state = @{
        light = $Catalog.defaults.light
        dark  = $Catalog.defaults.dark
    }
    if (Test-Path -LiteralPath $StatePath) {
        try {
            $saved = ConvertFrom-Json (Read-Utf8Text $StatePath)
            foreach ($mode in 'light', 'dark') {
                if ($saved.PSObject.Properties[$mode]) {
                    $tid = $saved.$mode
                    if ($ById.ContainsKey($tid) -and $ById[$tid].appearance -eq $mode) {
                        $state[$mode] = $tid
                    }
                }
            }
        }
        catch { }
    }
    return $state
}

function Save-State {
    param($State)
    $obj = [pscustomobject]@{
        light = $State.light
        dark  = $State.dark
    }
    Write-Utf8Text $StatePath ((Format-JsonClean $obj) + "`n")
}

function Get-ConfigSnapshot {
    $wtPath = Find-WindowsTerminalSettings
    $snap = @{
        herdr  = $null
        wtPath = $wtPath
        wt     = $null
        zed    = $null
        vscode = $null
    }
    if (Test-Path -LiteralPath $HerdrPath) { $snap.herdr = Read-Utf8Text $HerdrPath }
    if ($wtPath -and (Test-Path -LiteralPath $wtPath)) { $snap.wt = Read-Utf8Text $wtPath }
    if (Test-Path -LiteralPath $ZedSettingsPath) { $snap.zed = Read-Utf8Text $ZedSettingsPath }
    if (Test-Path -LiteralPath $VsCodeSettingsPath) { $snap.vscode = Read-Utf8Text $VsCodeSettingsPath }
    return $snap
}

function Restore-ConfigSnapshot {
    param($Snap)
    if ($null -ne $Snap.herdr) { Write-Herdr $Snap.herdr }
    if ($Snap.wtPath -and $null -ne $Snap.wt) { Write-Utf8Text $Snap.wtPath $Snap.wt }
    if ($null -ne $Snap.zed) { Write-Utf8Text $ZedSettingsPath $Snap.zed }
    if ($null -ne $Snap.vscode) { Write-Utf8Text $VsCodeSettingsPath $Snap.vscode }
    Reset-OscPalette
}

function Format-Swatches {
    param([array] $Swatches)
    $sb = New-Object System.Text.StringBuilder
    foreach ($hex in @($Swatches)) {
        $h = $hex.TrimStart('#')
        $r = [Convert]::ToInt32($h.Substring(0, 2), 16)
        $g = [Convert]::ToInt32($h.Substring(2, 2), 16)
        $b = [Convert]::ToInt32($h.Substring(4, 2), 16)
        [void]$sb.Append("$Esc[38;2;$r;$g;${b}m" + [string]([char]0x2588) + [string]([char]0x2588))
    }
    [void]$sb.Append("$Esc[0m")
    return $sb.ToString()
}

function Render-Tui {
    param([array] $Themes, [int] $Index, [string] $SavedId, [string] $OsMode)
    if ($OsMode -eq 'dark') { $modeLabel = 'Dark' } else { $modeLabel = 'Light' }
    $maxLen = 0
    foreach ($t in $Themes) {
        if ($t.name.Length -gt $maxLen) { $maxLen = $t.name.Length }
    }
    $lines = New-Object System.Collections.ArrayList
    [void]$lines.Add("$Esc[1mchange-theme$Esc[0m  $Esc[2mOS appearance: $modeLabel$Esc[0m")
    [void]$lines.Add('')
    for ($i = 0; $i -lt $Themes.Count; $i++) {
        $t = $Themes[$i]
        $isSel = ($i -eq $Index)
        $isSaved = ($t.id -eq $SavedId)
        if ($isSel) { $ptr = "$Esc[1;36m>$Esc[0m" } else { $ptr = ' ' }
        if ($isSaved) { $mark = "$Esc[32m*$Esc[0m" } else { $mark = ' ' }
        $swatches = Format-Swatches $t.swatches
        $padded = $t.name.PadRight($maxLen)
        if ($isSel) {
            [void]$lines.Add("  $ptr $mark $Esc[1;7m $padded $Esc[0m  $swatches")
        }
        else {
            [void]$lines.Add("  $ptr $mark  $padded   $swatches")
        }
    }
    [void]$lines.Add('')
    $sq = [string]([char]0x25A0)
    $ansiStrip = "$Esc[31m$sq red$Esc[0m $Esc[32m$sq green$Esc[0m $Esc[33m$sq yellow$Esc[0m $Esc[34m$sq blue$Esc[0m $Esc[35m$sq magenta$Esc[0m $Esc[36m$sq cyan$Esc[0m"
    [void]$lines.Add("  $ansiStrip")
    [void]$lines.Add('')
    [void]$lines.Add("  $Esc[2mUp/Down or j/k: preview live   Enter: confirm   Esc/q: cancel$Esc[0m")
    [Console]::Write("$Esc[H$Esc[J" + ($lines -join "`r`n") + "`r`n")
}

$Catalog = ConvertFrom-Json (Read-Utf8Text (Find-CatalogPath))
$ById = @{}
foreach ($t in $Catalog.themes) { $ById[$t.id] = $t }
$OsMode = Get-OsAppearance
$State = Load-State $Catalog $ById
$Available = @($Catalog.themes | Where-Object { $_.appearance -eq $OsMode })
$SchemeLookup = Load-SchemeLookup

if ($Current) {
    Write-Host "os=$OsMode light=$($State.light) dark=$($State.dark)"
    exit 0
}

if ($List) {
    Write-Host "Available $OsMode themes:"
    foreach ($t in $Available) {
        if ($t.id -eq $State[$OsMode]) { $m = '*' } else { $m = ' ' }
        Write-Host ("  $m {0,-18} {1}" -f $t.id, $t.name)
    }
    exit 0
}

if ($Theme) {
    $q = $Theme.Trim().ToLowerInvariant()
    $match = $null
    foreach ($t in $Catalog.themes) {
        if ($t.id.ToLowerInvariant() -eq $q -or $t.name.ToLowerInvariant() -eq $q) {
            $match = $t
            break
        }
    }
    if (-not $match) {
        Write-Error "Unknown theme: $Theme"
        exit 2
    }
    if ($match.appearance -ne $OsMode) {
        Write-Error "'$($match.name)' is a $($match.appearance) theme, but Windows is currently in $OsMode mode."
        exit 2
    }
    $State[$OsMode] = $match.id
    Apply-Themes $ById $State $OsMode $SchemeLookup
    Save-State $State
    Write-Host "Theme set to $($match.name) ($OsMode)."
    exit 0
}

if ($Available.Count -eq 0) {
    Write-Error "No themes configured for $OsMode mode."
    exit 1
}

$SavedId = $State[$OsMode]
$Index = 0
for ($i = 0; $i -lt $Available.Count; $i++) {
    if ($Available[$i].id -eq $SavedId) { $Index = $i; break }
}

$OriginalSnapshot = Get-ConfigSnapshot
$PreviewState = @{
    light = $State.light
    dark  = $State.dark
}
$Confirmed = $false

try {
    [Console]::Write("$Esc[?1049h$Esc[?25l")
    Render-Tui $Available $Index $SavedId $OsMode
    while ($true) {
        $key = [Console]::ReadKey($true)
        $newIndex = $Index
        if ($key.Key -eq [ConsoleKey]::UpArrow -or $key.KeyChar -eq 'k') {
            $newIndex = ($Index - 1 + $Available.Count) % $Available.Count
        }
        elseif ($key.Key -eq [ConsoleKey]::DownArrow -or $key.KeyChar -eq 'j') {
            $newIndex = ($Index + 1) % $Available.Count
        }
        elseif ($key.Key -eq [ConsoleKey]::Home -or $key.KeyChar -eq 'g') {
            $newIndex = 0
        }
        elseif ($key.Key -eq [ConsoleKey]::End -or $key.KeyChar -eq 'G') {
            $newIndex = $Available.Count - 1
        }
        elseif ($key.Key -eq [ConsoleKey]::Enter) {
            $Confirmed = $true
            break
        }
        elseif ($key.Key -eq [ConsoleKey]::Escape -or $key.KeyChar -eq 'q') {
            break
        }
        elseif ($key.Key -eq [ConsoleKey]::C -and ($key.Modifiers -band [ConsoleModifiers]::Control)) {
            break
        }
        else {
            continue
        }

        if ($newIndex -ne $Index) {
            $Index = $newIndex
            $PreviewState[$OsMode] = $Available[$Index].id
            Apply-Themes $ById $PreviewState $OsMode $SchemeLookup
            Render-Tui $Available $Index $SavedId $OsMode
        }
    }
}
finally {
    [Console]::Write("$Esc[?25h$Esc[?1049l")
}

if ($Confirmed) {
    $chosen = $Available[$Index]
    $PreviewState[$OsMode] = $chosen.id
    Apply-Themes $ById $PreviewState $OsMode $SchemeLookup
    Save-State $PreviewState
    Write-Host "Theme set to $($chosen.name) ($OsMode)."
    exit 0
}

Restore-ConfigSnapshot $OriginalSnapshot
Write-Host 'Cancelled; theme unchanged.'
exit 0
