# Applies this repo's Windows-side configs: Zed (settings + Yorha palette),
# Herdr and its Herdscope plugin (installing the Windows patch), Windows Terminal
# (YoRHa color schemes merged into its own settings.json) and the PowerShell profile.
# Windows apps rewrite their own config files, so these are copied rather than
# symlinked; an existing file is backed up once to <name>.bak before being replaced.
#
#   powershell -NoProfile -File windows\apply.ps1 [-DryRun] [-Light | -Dark]
#
# The palette follows Windows' own light/dark setting
# (HKCU\...\Themes\Personalize\AppsUseLightTheme, 0 = dark), the same idea as the
# macOS .zshrc reading AppleInterfaceStyle. -Light / -Dark override it.

param([switch] $DryRun, [switch] $Light, [switch] $Dark)

$ErrorActionPreference = 'Stop'

$RepoRoot = Split-Path -Parent $PSScriptRoot

function Get-YorhaMode {
    if ($Light -and $Dark) {
        Write-Host 'error: -Light and -Dark conflict'
        exit 2
    }
    if ($Light) { return 'light' }
    if ($Dark) { return 'dark' }
    $mode = 'light'
    try {
        $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey(
            'Software\Microsoft\Windows\CurrentVersion\Themes\Personalize')
        if ($key -and $key.GetValue('AppsUseLightTheme') -eq 0) { $mode = 'dark' }
    }
    catch { }
    if ($env:YORHA_MODE -eq 'light' -or $env:YORHA_MODE -eq 'dark') { $mode = $env:YORHA_MODE }
    return $mode
}

$YorhaMode = Get-YorhaMode
$YorhaScheme = if ($YorhaMode -eq 'light') { 'Yorha' } else { 'Yorha Dark' }

function Read-Text {
    param([string] $Path)
    $t = [System.IO.File]::ReadAllText($Path, [System.Text.Encoding]::UTF8)
    # Git checks these out with CRLF on Windows; keep the apps' files LF.
    $t -replace "`r`n", "`n"
}

function Write-Text {
    param([string] $Path, [string] $Text)
    $dir = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
    }
    # .NET writes UTF-8 without a BOM, which JSON/TOML parsers expect.
    [System.IO.File]::WriteAllText($Path, $Text, (New-Object System.Text.UTF8Encoding($false)))
}

function Backup-Once {
    param([string] $Path)
    # Keep the pre-dotfiles original: only create the .bak if there is no backup
    # yet, so later runs never overwrite it.
    if ((Test-Path -LiteralPath $Path) -and -not (Test-Path -LiteralPath "$Path.bak")) {
        Copy-Item -LiteralPath $Path -Destination "$Path.bak"
        Write-Host "backed up: $Path.bak"
    }
}

function Install-File {
    param([string] $Source, [string] $Target, [scriptblock] $Transform, [string] $RequireDir)

    if ($RequireDir -and -not (Test-Path -LiteralPath $RequireDir)) {
        Write-Host "skip (not installed: $RequireDir)"
        return
    }
    if (-not (Test-Path -LiteralPath $Source)) {
        Write-Host "skip (missing source): $Source"
        return
    }
    $new = Read-Text $Source
    if ($Transform) { $new = & $Transform $new }
    if ((Test-Path -LiteralPath $Target) -and ((Read-Text $Target) -eq $new)) {
        Write-Host "up to date: $Target"
        return
    }
    if ($DryRun) {
        Write-Host "would write: $Target"
        return
    }
    Backup-Once $Target
    Write-Text $Target $new
    Write-Host "wrote: $Target"
}

function Set-KanataStartup {
    # kanata reads its config but never rewrites it, so the Startup shortcut points
    # straight at the repo's kanata.kbd (live reload follows repo edits). Only an
    # existing shortcut is updated; kanata itself is installed by hand.
    $link = Join-Path ([Environment]::GetFolderPath('Startup')) 'kanata.lnk'
    if (-not (Test-Path -LiteralPath $link)) {
        Write-Host "skip (not installed: $link)"
        return
    }
    $arguments = '--cfg "' + (Join-Path $RepoRoot 'kanata.kbd') + '"'
    $shortcut = (New-Object -ComObject WScript.Shell).CreateShortcut($link)
    if ($shortcut.Arguments -eq $arguments) {
        Write-Host "up to date: $link"
        return
    }
    if ($DryRun) {
        Write-Host "would write: $link"
        return
    }
    Backup-Once $link
    $shortcut.Arguments = $arguments
    $shortcut.Save()
    Write-Host "wrote: $link (restart kanata to load it)"
}

function Merge-ByName {
    param([array] $Existing, [array] $Incoming)
    $list = New-Object System.Collections.ArrayList
    foreach ($item in @($Existing)) { [void] $list.Add($item) }
    foreach ($item in @($Incoming)) {
        $index = -1
        for ($i = 0; $i -lt $list.Count; $i++) {
            if ($list[$i].name -eq $item.name) { $index = $i; break }
        }
        if ($index -ge 0) { $list[$index] = $item } else { [void] $list.Add($item) }
    }
    , @($list)
}

function Invoke-Native {
    # Native stderr becomes a terminating error under $ErrorActionPreference = 'Stop',
    # so command probes run with it relaxed and report only their exit code and output.
    param([string] $Program, [string[]] $Arguments)

    $old = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $code = -1
    $output = ''
    try {
        try {
            $output = (& $Program @Arguments 2>&1) -join "`n"
            if ($null -eq $LASTEXITCODE) { $code = 0 } else { $code = $LASTEXITCODE }
        }
        catch {
            $output = $_.Exception.Message
        }
    }
    finally {
        $ErrorActionPreference = $old
    }
    return [pscustomobject]@{ Code = $code; Output = $output }
}

function Test-Python3 {
    param([string] $Program)

    $result = Invoke-Native $Program @('-c', 'import sys; print(1 if sys.version_info >= (3, 11) else 0)')
    return $result.Code -eq 0 -and $result.Output.Trim() -eq '1'
}

function Ensure-Python3 {
    # Herdr runs plugin commands as plain `python3`. Python's launcher chooses the
    # newest Python by default, and a copy of py.exe named python3.exe does too.
    $command = Get-Command python3 -ErrorAction SilentlyContinue
    if ($command -and $command.Source -notlike '*\Microsoft\WindowsApps\*' -and (Test-Python3 $command.Source)) {
        return
    }
    $launcher = Get-Command py -ErrorAction SilentlyContinue
    if ($launcher) {
        $folder = Split-Path -Parent $launcher.Source
        $alias = Join-Path $folder 'python3.exe'
        if (-not (Test-Path -LiteralPath $alias)) {
            if ($DryRun) {
                Write-Host "would write: $alias"
                return
            }
            Copy-Item -LiteralPath $launcher.Source -Destination $alias
            Write-Host "wrote: $alias"
        }
        if (Test-Python3 $alias) {
            $resolved = Get-Command python3 -ErrorAction SilentlyContinue
            if (-not $resolved -or $resolved.Source -ne $alias) {
                Write-Host "warning: put $folder before other python3 entries on PATH"
            }
            return
        }
    }
    Write-Host 'warning: Herdscope needs Python 3.11+ as python3 on PATH'
}

function Get-HerdscopePlugin {
    $result = Invoke-Native 'herdr' @('plugin', 'list', '--json')
    if ($result.Code -ne 0) {
        return $null
    }
    try {
        $plugins = ($result.Output | ConvertFrom-Json).result.plugins
        return @($plugins) | Where-Object { $_.plugin_id -eq 'emanuel2718.herdscope' } | Select-Object -First 1
    }
    catch {
        return $null
    }
}

function Install-Herdscope {
    # Upstream Herdscope is macOS/Linux only, so a Windows install gets this repo's
    # patch. Herdr updates replace the managed checkout, so reapply after updating.
    if (-not (Get-Command herdr -ErrorAction SilentlyContinue)) {
        Write-Host 'skip (herdr not found)'
        return
    }
    $plugin = Get-HerdscopePlugin
    if (-not $plugin) {
        if ($DryRun) {
            Write-Host 'would install: Herdscope'
            return
        }
        Write-Host 'installing Herdscope'
        $install = Invoke-Native 'herdr' @('plugin', 'install', 'emanuel2718/herdscope', '--yes')
        if ($install.Code -ne 0) {
            Write-Host 'warning: could not install the Herdscope plugin'
            return
        }
        $plugin = Get-HerdscopePlugin
    }
    if (-not $plugin) {
        Write-Host 'warning: Herdscope is not registered'
        return
    }
    if (-not $plugin.source -or $plugin.source.kind -ne 'github') {
        Write-Host "skip patch (Herdscope is linked locally): $($plugin.plugin_root)"
        return
    }
    $patch = Join-Path $RepoRoot 'windows\herdscope-windows.patch'
    if (-not (Test-Path -LiteralPath $patch)) {
        Write-Host "skip (missing patch): $patch"
        return
    }
    $applied = Invoke-Native 'git' @('-C', $plugin.plugin_root, 'apply', '--reverse', '--check', $patch)
    if ($applied.Code -eq 0) {
        Write-Host 'up to date: Herdscope Windows patch'
        return
    }
    $clean = Invoke-Native 'git' @('-C', $plugin.plugin_root, 'apply', '--check', $patch)
    if ($clean.Code -ne 0) {
        Write-Host 'warning: Herdscope patch no longer applies; update windows\herdscope-windows.patch'
        return
    }
    if ($DryRun) {
        Write-Host "would patch: $($plugin.plugin_root)"
        return
    }
    $result = Invoke-Native 'git' @('-C', $plugin.plugin_root, 'apply', $patch)
    if ($result.Code -eq 0) {
        Write-Host 'patched: Herdscope for Windows'
    }
    else {
        Write-Host 'warning: could not apply the Herdscope Windows patch'
    }
}

function Install-WindowsTerminal {
    param([string[]] $Sources)

    # A Microsoft Store install keeps its settings inside the installed package's
    # LocalState folder; the unpackaged build uses
    # %LOCALAPPDATA%\Microsoft\Windows Terminal\settings.json. Only Fragments\
    # under the latter is read by the Store build, so target whichever exists and
    # never create a file for a build that is not there.
    $Target = $null
    $candidates = @(
        "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json",
        "$env:LOCALAPPDATA\Microsoft\Windows Terminal\settings.json"
    )
    foreach ($candidate in $candidates) {
        if (Test-Path -LiteralPath $candidate) { $Target = $candidate; break }
    }
    if (-not $Target) {
        Write-Host "skip (Windows Terminal settings.json not found; not installed?)"
        return
    }

    $incomingSchemes = @()
    foreach ($src in $Sources) {
        if (-not (Test-Path -LiteralPath $src)) {
            Write-Host "skip (missing source): $src"
            continue
        }
        try {
            $defs = ConvertFrom-JSON (Read-Text $src)
            if ($defs -and $defs.schemes) {
                $incomingSchemes += @($defs.schemes)
            }
        }
        catch {
            Write-Host "skip (could not parse JSON in ${src}: $($_.Exception.Message))"
            return
        }
    }
    if ($incomingSchemes.Count -eq 0) {
        return
    }

    try {
        if (Test-Path -LiteralPath $Target) {
            $settings = ConvertFrom-JSON (Read-Text $Target)
        }
        else { $settings = $null }
    }
    catch {
        Write-Host "skip (could not parse JSON: $($_.Exception.Message))"
        return
    }
    if (-not $settings) { $settings = [pscustomobject]@{} }

    if (-not $settings.PSObject.Properties['schemes']) {
        Add-Member -InputObject $settings -MemberType NoteProperty -Name schemes -Value @()
    }
    $settings.schemes = Merge-ByName $settings.schemes $incomingSchemes
    if (-not $settings.PSObject.Properties['profiles']) {
        Add-Member -InputObject $settings -MemberType NoteProperty -Name profiles -Value ([pscustomobject]@{})
    }
    if (-not $settings.profiles.PSObject.Properties['defaults']) {
        Add-Member -InputObject $settings.profiles -MemberType NoteProperty -Name defaults -Value ([pscustomobject]@{})
    }
    # Drop whichever selector we wrote before so colorScheme and theme never fight.
    foreach ($key in 'theme', 'colorScheme') {
        if ($settings.profiles.defaults.PSObject.Properties[$key]) {
            $settings.profiles.defaults.PSObject.Properties.Remove($key)
        }
    }
    # The scheme is this machine's, not the file's: it comes from the Windows
    # light/dark setting (or -Light / -Dark).
    Add-Member -InputObject $settings.profiles.defaults -MemberType NoteProperty -Name colorScheme -Value $YorhaScheme -Force
    # An earlier run may also have set a top-level theme pointing at a themes entry
    # that no longer exists; drop it so nothing stale is left behind.
    if ($settings.PSObject.Properties['theme'] -and $settings.theme -eq 'YoRHa') {
        $settings.PSObject.Properties.Remove('theme')
    }

    # Runs from before selected a "YoRHa" themes entry; drop it so only the
    # explicit colorScheme is left in control.
    if ($settings.PSObject.Properties['themes']) {
        $settings.themes = @($settings.themes | Where-Object { $_.name -ne 'YoRHa' })
    }

    # ConvertTo-JSON escapes < > & ' as \u00xx; put them back so profile commandlines
    # stay readable. Note: this rewrite drops any comments in the settings file.
    $new = ($settings | ConvertTo-JSON -Depth 12) -replace "`r`n", "`n"
    $new = $new.Replace('\u003c', '<').Replace('\u003e', '>').Replace('\u0026', '&').Replace('\u0027', '''')
    if ((Test-Path -LiteralPath $Target) -and ((Read-Text $Target) -eq $new)) {
        Write-Host "up to date: $Target"
        return
    }
    if ($DryRun) {
        Write-Host "would write: $Target"
        return
    }
    Backup-Once $Target
    Write-Text $Target $new
    Write-Host "wrote: $Target ($YorhaScheme)"
}

function Install-VsCodeThemes {
    $codeCmd = Get-Command code -ErrorAction SilentlyContinue
    if (-not $codeCmd) {
        Write-Host 'skip (VS Code CLI not found)'
        return
    }
    $vsixFiles = Get-ChildItem -LiteralPath (Join-Path $RepoRoot 'themes\vscode') -Filter 'yorha-*.vsix' -ErrorAction SilentlyContinue
    foreach ($vsix in @($vsixFiles)) {
        if ($DryRun) {
            Write-Host "would install VS Code extension: $($vsix.Name)"
        }
        else {
            & $codeCmd.Source --install-extension $vsix.FullName | Out-Null
            if ($LASTEXITCODE -ne 0) {
                Write-Host "warn: could not install VS Code extension: $($vsix.Name)"
            }
        }
    }
    $catalogPath = Join-Path $RepoRoot 'themes\catalog.json'
    if (Test-Path -LiteralPath $catalogPath) {
        try {
            $catalog = ConvertFrom-JSON (Read-Text $catalogPath)
            foreach ($ext in @($catalog.vscodeExtensions)) {
                if ($DryRun) {
                    Write-Host "would install VS Code extension: $ext"
                }
                else {
                    & $codeCmd.Source --install-extension $ext | Out-Null
                    if ($LASTEXITCODE -ne 0) {
                        Write-Host "warn: could not install VS Code extension: $ext"
                    }
                }
            }
        }
        catch {
            Write-Host "warn: could not read catalog.json for VS Code extensions: $($_.Exception.Message)"
        }
    }
}

# Zed: settings plus the local Yorha and Everforest palettes. Zed rewrites
# settings.json itself, so this file replaces it wholesale - edit
# windows/zed.settings.json instead of adding settings in %APPDATA%.
Install-File (Join-Path $RepoRoot 'windows\zed.settings.json') "$env:APPDATA\Zed\settings.json" $null "$env:APPDATA\Zed"
Install-File (Join-Path $RepoRoot 'themes\zed\yorha.json') "$env:APPDATA\Zed\themes\yorha.json" $null "$env:APPDATA\Zed"
Install-File (Join-Path $RepoRoot 'themes\zed\everforest.json') "$env:APPDATA\Zed\themes\everforest.json" $null "$env:APPDATA\Zed"
Install-File (Join-Path $RepoRoot 'themes\zed\oled.json') "$env:APPDATA\Zed\themes\oled.json" $null "$env:APPDATA\Zed"

# Herdr: same tracked config as macOS/Linux; theme = "terminal" then follows
# the Windows Terminal palette installed below. default_shell names a Unix zsh,
# so drop it here and let herdr use its Windows default.
Install-File (Join-Path $RepoRoot 'herdr.toml') "$env:APPDATA\herdr\config.toml" {
    param([string] $Text)
    $Text -replace '(?m)^default_shell[ \t]*=.*(\r?\n)?', ''
} "$env:APPDATA\herdr"

# Herdscope (the fuzzy finder bound in herdr.toml) and the Python it needs.
Ensure-Python3
Install-Herdscope

# Windows Terminal: merge YoRHa and catalog schemes and select the palette for this machine.
Install-WindowsTerminal @(
    (Join-Path $RepoRoot 'themes\windows-terminal\yorha.schemes.json'),
    (Join-Path $RepoRoot 'themes\windows-terminal\catalog.schemes.json')
)

# Interactive cross-app theme selector (invoked via `change-theme` in PowerShell).
$ThemeToolDir = Join-Path $HOME '.config\change-theme'
Install-File (Join-Path $RepoRoot 'windows\change-theme.ps1') (Join-Path $ThemeToolDir 'change-theme.ps1')
Install-File (Join-Path $RepoRoot 'themes\catalog.json') (Join-Path $ThemeToolDir 'catalog.json')
Install-File (Join-Path $RepoRoot 'themes\windows-terminal\yorha.schemes.json') (Join-Path $ThemeToolDir 'yorha.schemes.json')
Install-File (Join-Path $RepoRoot 'themes\windows-terminal\catalog.schemes.json') (Join-Path $ThemeToolDir 'catalog.schemes.json')

# VS Code: YoRHa local VSIX plus official extensions from themes/catalog.json.
Install-VsCodeThemes

# kanata: the shared kanata.kbd, run from the Startup folder shortcut.
Set-KanataStartup

# PowerShell profile (Windows PowerShell 5.1 path); it detects the mode itself.
$Documents = [Environment]::GetFolderPath('MyDocuments')
Install-File (Join-Path $RepoRoot 'windows\powershell.profile.ps1') "$Documents\WindowsPowerShell\Microsoft.PowerShell_profile.ps1"

Write-Host "Done (mode: $YorhaMode). Windows Terminal resolves its palette at startup: quit it and relaunch."
