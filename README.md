# dotfiles

Personal one-shot setup for a clean shell environment.

## Supported Systems

- Ubuntu 22.04 or newer and Debian 12 or newer
- Current Arch Linux and Arch-based distributions
- WSL2 running one of the supported Linux distributions
- Current macOS releases
- The Windows host of a WSL2 setup, configured with `windows\apply.ps1` (see
  below); `install.sh` itself only runs on Linux and macOS

Other Linux package managers are intentionally unsupported.

## Bootstrap

Install Git before cloning the repository. On Debian, Ubuntu, or an equivalent
WSL2 distribution:

```sh
sudo apt-get update
sudo apt-get install -y git
```

On Arch or an Arch-based WSL2 distribution:

```sh
sudo pacman -Syu --needed git
```

On a clean macOS installation, install the Command Line Tools and wait for the
installation to finish:

```sh
xcode-select --install
```

Then clone and run the installer as your regular user. The account must have
`sudo` access; do not run the installer itself with `sudo`.

```sh
git clone https://github.com/lork27/dotfiles.git ~/dotfiles
cd ~/dotfiles
./install.sh
```

Homebrew is installed automatically on macOS when it is missing. Its installer
may request a password or confirmation.

## Installed Tools

The script installs and configures:

- Git
- Herdr (terminal multiplexer) with the Herdscope plugin
- Zsh and Oh My Zsh
- tmux
- zoxide
- Neovim
- Fastfetch
- Neru (keyboard-driven mouse control)
- `dig`
- Ghostty terminfo for SSH sessions
- NVM
- The latest Node.js LTS release
- The latest pnpm release

Arch systems receive a full `pacman -Syu` upgrade before dependencies are
installed. Debian and Ubuntu use their configured APT repositories. If zoxide
or Fastfetch is unavailable through APT, the installer downloads it from the
project's upstream GitHub repository.

The installer automatically changes the login shell to Zsh. Start a new
terminal after it completes, or run:

```sh
exec zsh
```

## Configuration Links

All systems receive these links:

- `.zshrc` to `~/.zshrc`
- `.tmux.conf` to `~/.tmux.conf`

Native Linux and macOS also link `zed.settings.json` to
`~/.config/zed/settings.json`, `ghostty.config` to `~/.config/ghostty/config`,
`neru.toml` to `~/.config/neru/config.toml`, `herdr.toml` to
`~/.config/herdr/config.toml`, `bin/change-theme` to `~/.local/bin/change-theme`,
and the theme files under `themes/` (see below).

Herdr's saved SSH machine list lives in per-client state
(`~/.local/state/herdr/client/endpoints.json`) and herdr refuses to write it
through a symlink, so it is not linked from these dotfiles. Instead, the
catalog is kept as `herdr-endpoints.json` and `./herdr-sync-machines.sh` pushes
it to every saved machine over SSH (`--pull <ssh-target>` fetches one back).
macOS additionally links `kanata.kbd` to `~/.config/kanata/kanata.kbd`.

WSL2 skips the Zed, Kanata, Neru, and Herdr links because those applications normally
run on the Windows host. tmux clipboard copying uses `clip.exe` inside WSL2,
`pbcopy` on macOS, and `wl-copy` or `xclip` when available on native Linux.

Zed, Ghostty, and Kanata themselves are not installed automatically. Neru is:
on macOS it is installed from the `y3owk1n/tap` Homebrew cask, and on Linux the
installer downloads the release build from the upstream project after adding
the required runtime libraries.

### Kanata on macOS

`kanata.kbd` is a single config for the built-in keyboard, the NK65, and the
Keychron K2. Per-keyboard differences (the NK65's Windows modifier row, the K2's
home-row and Escape tweaks) use `switch` with `device-history`. kanata only grabs
keyboards when it starts, so two launchd daemons in `launchd/` run it:

- `com.kanata.remap.plist` runs kanata with `~/.config/kanata/kanata.kbd`.
- `com.kanata.watch.plist` polls for the external keyboards every 2s and
  restarts kanata when one is plugged in or removed. Keep its names in sync
  with `macos-dev-names-include`.

They are system daemons with an absolute path to the config, so install them by
hand (`install.sh` does not run as root):

```sh
sudo cp launchd/com.kanata.*.plist /Library/LaunchDaemons/
sudo chown root:wheel /Library/LaunchDaemons/com.kanata.*.plist
sudo launchctl bootstrap system /Library/LaunchDaemons/com.kanata.remap.plist
sudo launchctl bootstrap system /Library/LaunchDaemons/com.kanata.watch.plist
```

The config is a symlink into this repo, so the kanata binary needs Full Disk
Access as well as Input Monitoring and Accessibility (named "Device Control and
Data Access" on newer macOS) in System Settings → Privacy & Security. Grant them
to the real binary (`readlink -f "$(which kanata)"`), and again after rebuilding it.
The NK65's Caps Lock must send plain `KC_CAPS` (set in VIA) so kanata handles the
Esc/Ctrl tap-hold.

## YoRHa Themes

The optional Light, Dark and OLED v2 variants keep the original defaults.
Run `change-theme yorha-light-v2` in light mode or `change-theme yorha-dark-v2`
or `change-theme yorha-oled-v2` in dark mode. Herdr follows the terminal and uses the v2 sidebar, panel, focus and
selection colors from `themes/catalog.json`. Run `change-theme` and confirm
your v2 choice again to update an existing installation. The switcher inserts
a marked block under the stock terminal theme, reloads Herdr when available,
and removes that block when both slots use other themes. Canceling restores the
previous config. Existing custom themes are left alone. On systems where
`config.toml` links to `herdr.toml`, switching changes that tracked file.
On Windows, rerun `windows/apply.ps1` to refresh the installed switcher and catalog.
VS Code uses inverted active tabs. Zed keeps the shared tab text readable
with a contrasting surface and highlights the focused pane.


`themes/` holds the NieR: Automata YoRHa palettes shared across this machine's
apps, so light/dark mode follows the OS appearance everywhere:

- `themes/zed/yorha.json` links to `~/.config/zed/themes/yorha.json` and provides
  Zed's `Yorha` (light), `Yorha Dark`, and `Yorha OLED` (`#000000`) themes;
  `themes/zed/everforest.json` links to `~/.config/zed/themes/everforest.json` for
  `Everforest Light`/`Everforest Dark`, and `themes/zed/oled.json` links to
  `~/.config/zed/themes/oled.json` for `Modus Vivendi` and `Oxocarbon OLED`.
  `zed.settings.json` selects themes with `"theme": {"mode": "system", ...}` and
  auto-installs the `catppuccin`, `tokyo-night`, and `kanagawa-themes` Zed extensions.
- `themes/ghostty/yorha`, `themes/ghostty/yorha-dark`, `themes/ghostty/yorha-oled`,
  `themes/ghostty/yorha-light-v2`, `themes/ghostty/yorha-dark-v2`,
  `themes/ghostty/yorha-oled-v2`, and `themes/ghostty/oxocarbon-oled` link into `~/.config/ghostty/themes/`; the
  Ghostty config defaults to `theme = light:yorha,dark:yorha-dark` and loads an
  optional runtime override from `~/.config/ghostty/theme.conf` written by
  `change-theme`.
- `themes/opencode/*.json` links into `~/.config/opencode/themes/`; these are
  V1-format palettes (auto-migrated by OpenCode v2) generated from the Ghostty
  files with `python3 themes/opencode/gen-themes.py` — rerun it after editing
  `themes/ghostty/*` and commit the output. Entries in `themes/catalog.json`
  without an `opencode` key (for example Modus Vivendi) leave the current
  OpenCode selection untouched; entries with one write the name and an explicit
  mode into `~/.config/opencode/cli.json`, which must already exist for the
  update to apply. OpenCode follows along the next time `change-theme` runs
  rather than switching on its own like Ghostty and Zed do. The links are
  skipped inside WSL2, matching the Ghostty/Zed behavior there.
- `themes/vscode/yorha-*.vsix` is installed as the `yorha.yorha-theme` VS Code
  extension (only when the `code` CLI is available), alongside the official VS Code
  theme extensions listed in `themes/catalog.json`; VS Code settings select them
  with `window.autoDetectColorScheme` plus
  `workbench.preferredLightColorTheme`/`workbench.preferredDarkColorTheme`.
- `themes/vscode/yorha-theme/` is the extension source; run
  `themes/vscode/build-vsix.sh` after editing it, then commit the rebuilt vsix.
- `themes/windows-terminal/yorha.schemes.json` and
  `themes/windows-terminal/catalog.schemes.json` hold the YoRHa and curated catalog
  color schemes. `windows\apply.ps1` merges them into Windows Terminal's own
  `settings.json` and sets `profiles.defaults.colorScheme` to the scheme for this
  machine. In each original YoRHa scheme the slot on the background side (`black` in Yorha Dark,
  `white` in Yorha) equals the background, as in Windows Terminal's built-in schemes;
  ink, paper, hues and selection colors match `themes/ghostty/*`. Two Windows Terminal
  details: a Microsoft Store install keeps its settings under
  `%LOCALAPPDATA%\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\`
  (only `Fragments\` under `%LOCALAPPDATA%\Microsoft\Windows Terminal\` is read from
  there), and the palette is resolved when the process starts, so quit it completely
  and relaunch after any change. Herdr's `theme = "terminal"` follows this palette when
  it runs inside Windows Terminal.

### Interactive Theme Switcher (`change-theme`)

Run `change-theme` on macOS, Linux, or Windows PowerShell to interactively switch
themes in real time across Ghostty (or Windows Terminal), Herdr, Zed, VS Code,
and OpenCode (macOS and Linux only):

- Reads the shared catalog in `themes/catalog.json` (YoRHa, Catppuccin, Gruvbox,
  Tokyo Night, Rosé Pine, One, Solarized, Everforest, Kanagawa, plus pure-black
  `#000000` OLED dark options: YoRHa OLED, Modus Vivendi, and Oxocarbon OLED).
- Filters the list to the host OS appearance (dark themes when the OS is dark,
  light themes when the OS is light) and stores light and dark selections
  independently in `~/.config/change-theme/state.json`.
- Moving with `↑`/`↓` (or `j`/`k`) previews the highlighted theme live across all
  installed apps; `Enter` confirms and `Esc`/`q` cancels and restores the previous
  configuration. Also supports `change-theme --list`, `change-theme --current`,
  and `change-theme <id-or-name>` (`-List`/`-Current` on PowerShell).

## Windows Host

The Windows side of these dotfiles is applied with PowerShell instead of `install.sh`,
because Windows apps rewrite their own config files (so files are copied, not linked):

```powershell
powershell -NoProfile -File windows\apply.ps1     # -Light / -Dark override the detected mode
```

The script is idempotent, stops on the first error, backs a replaced file up to
`<name>.bak` once (the pre-dotfiles original is never overwritten), and applies:

- `windows\zed.settings.json` to `%APPDATA%\Zed\settings.json`, plus
  `themes\zed\yorha.json`, `themes\zed\everforest.json`, and `themes\zed\oled.json`
  to `%APPDATA%\Zed\themes\`. Zed rewrites its own settings file, so it is replaced
  wholesale - edit `windows\zed.settings.json` instead of adding settings in `%APPDATA%`.
- `herdr.toml` (the same file as on macOS/Linux) to
  `%APPDATA%\herdr\config.toml`
- installs [Herdscope](https://github.com/emanuel2718/herdscope) when `herdr` is
  present, applies `windows\herdscope-windows.patch` to its managed checkout, and
  makes `python3` resolve to Python 3.11+ (copying `py.exe` to `python3.exe` in
  the launcher folder when needed). A `herdr plugin update` replaces the
  checkout, so rerun this script afterwards.
- `themes\windows-terminal\yorha.schemes.json` and
  `themes\windows-terminal\catalog.schemes.json` merged into Windows Terminal's
  `settings.json` (Store installs: `%LOCALAPPDATA%\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\`).
  The merge rewrites that file, so comments in it are lost; a file it cannot parse
  (for example one with `//` comments) is skipped with a message rather than rewritten.
- `windows\change-theme.ps1`, `themes\catalog.json`, and the Windows Terminal scheme
  files to `%USERPROFILE%\.config\change-theme\` (invoked via the `change-theme`
  function in the PowerShell profile)
- VS Code theme extensions (`themes\vscode\yorha-*.vsix` and the extensions in
  `themes\catalog.json`) when the `code` CLI is available
- the kanata Startup shortcut (`shell:startup\kanata.lnk`, when it exists) pointed at
  this repo's `kanata.kbd` with `--cfg`. kanata never rewrites its config, so it reads
  the tracked file directly. The standard `winIOv2` build cannot tell keyboards apart,
  so the NK65 and K2 both get the config's default behavior there (no K2-specific
  timing, no NK65 modifier swap), and the fn row layer is macOS-only.
- `windows\powershell.profile.ps1` to
  `Documents\WindowsPowerShell\Microsoft.PowerShell_profile.ps1` (the Windows PowerShell
  5.1 path, resolved from the user's Documents folder; PowerShell 7 uses
  `Documents\PowerShell\` and is not covered)

The PowerShell profile is the Windows counterpart of `.zshrc`: it launches Claude Code
with the matching `light-ansi`/`dark-ansi` theme and picks the palette mode. It does not
set console colors - those come from the Windows Terminal scheme, since Windows PowerShell
offers only the 16 named console colors. The mode follows Windows' own app appearance
setting
(`HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize\AppsUseLightTheme`,
0 = dark), mirroring how `.zshrc` reads `AppleInterfaceStyle` on macOS. Precedence is
`apply.ps1 -Light`/`-Dark`, then `YORHA_MODE=light|dark`, then the Windows setting.

## Neru

Neru is a keyboard-driven mouse controller (hints, grids, and vim keys). The
installer links `neru.toml` to `~/.config/neru/config.toml` and, on Linux,
registers a login service that starts the daemon at every session.

After the install:

- macOS: grant Accessibility (and Input Monitoring, for OCR hints) in
  System Settings › Privacy & Security, then start the daemon with
  `neru launch` or register it for login with `neru services install`.
- Linux: the daemon starts at login automatically. On Wayland, log out and back
  in once so the `input` group membership takes effect.

The default hotkeys are `Super+Shift+Space` (hints), `Super+Shift+G` (grid),
`Super+Shift+C` (recursive grid), `Super+Shift+B` (bisect), and
`Super+Shift+S` (scroll). `Super` is the Command key on macOS and the Super key
on Linux.

## Herdr And Herdscope

[Herdr](https://herdr.dev) is installed with its upstream installer (into
`~/.local/bin`) when missing, and the [Herdscope](https://github.com/emanuel2718/herdscope)
plugin is installed on top of it. `herdr.toml` is linked to
`~/.config/herdr/config.toml` and binds `prefix+f` to open Herdscope. After a fresh install,
reload Herdr's config with `herdr server reload-config` to pick up the key binding.

Upstream Herdscope supports only macOS and Linux, so on the Windows host
`windows\apply.ps1` installs it, applies `windows\herdscope-windows.patch` to the
managed checkout, and makes `python3` resolve to Python 3.11+ through the Python
launcher when it can. `herdr plugin update` replaces the patched checkout, so rerun
`apply.ps1` afterwards. The patch is only needed until Herdscope supports Windows upstream.

## Ghostty And SSH

Ghostty exports `TERM=xterm-ghostty`. The installer adds the appropriate
ncurses package and compiles the `xterm-ghostty` alias into `~/.terminfo` when
the operating system only provides a `ghostty` entry. If the entry remains
unavailable, `.zshrc` falls back to `TERM=xterm-256color` before Oh My Zsh is
loaded so that Backspace, Delete, and navigation keys continue to work.

## Backups And Recovery

Existing files are moved under
`~/.dotfiles-backups/<timestamp>-<process-id>/` before links are created. The
original directory structure is preserved. Incomplete Oh My Zsh and NVM
directories are backed up and reinstalled automatically.

To restore a file, remove its symlink and move the corresponding file from the
latest backup directory back to its original location.

## Verification

After opening a new terminal, verify the setup with:

```sh
command -v zsh tmux zoxide nvim fastfetch node npm pnpm herdr
printf '%s\n' "$SHELL"
```

The installer accepts no configuration options because it is intended for
this repository's fixed personal setup. Use `./install.sh --help` to display
its usage summary.
