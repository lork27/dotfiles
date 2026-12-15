#!/usr/bin/env bash

set -Eeuo pipefail

readonly SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly BACKUP_ROOT="$HOME/.dotfiles-backups"

PACKAGE_MANAGER=""
IS_WSL=false
BACKUP_DIR=""
LAST_BACKUP_DESTINATION=""

info() {
  printf '==> %s\n' "$*"
}

warn() {
  printf 'Warning: %s\n' "$*" >&2
}

die() {
  printf 'Error: %s\n' "$*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: ./install.sh

Set up these dotfiles on Debian/Ubuntu, Arch, WSL2, or macOS.
EOF
}

if [[ "$#" -gt 0 ]]; then
  case "$1" in
    -h|--help)
      usage
      exit 0
      ;;
    *)
      die "unknown option: $1"
      ;;
  esac
fi

run_privileged() {
  command -v sudo >/dev/null 2>&1 || die "sudo is required to install system packages"
  sudo "$@"
}

detect_platform() {
  [[ "${EUID}" -ne 0 ]] || die "run this installer as your regular user, not as root"

  case "$(uname -s)" in
    Darwin)
      PACKAGE_MANAGER=brew
      ;;
    Linux)
      case "$(uname -r)" in
        *[Mm]icrosoft*|*WSL*) IS_WSL=true ;;
      esac

      if command -v apt-get >/dev/null 2>&1; then
        PACKAGE_MANAGER=apt
      elif command -v pacman >/dev/null 2>&1; then
        PACKAGE_MANAGER=pacman
      else
        die "unsupported Linux distribution; apt or pacman is required"
      fi
      ;;
    *)
      die "unsupported operating system: $(uname -s)"
      ;;
  esac
}

install_homebrew() {
  local brew_path
  local installer

  if ! command -v brew >/dev/null 2>&1; then
    command -v curl >/dev/null 2>&1 || die "curl is required to install Homebrew"
    installer="$(mktemp "${TMPDIR:-/tmp}/homebrew-install.XXXXXX")"
    info "Installing Homebrew"

    if ! curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh -o "$installer"; then
      rm -f "$installer"
      die "could not download the Homebrew installer"
    fi
    if ! /bin/bash "$installer"; then
      rm -f "$installer"
      die "could not install Homebrew"
    fi
    rm -f "$installer"
  fi

  if command -v brew >/dev/null 2>&1; then
    brew_path="$(command -v brew)"
  elif [[ -x /opt/homebrew/bin/brew ]]; then
    brew_path=/opt/homebrew/bin/brew
  elif [[ -x /usr/local/bin/brew ]]; then
    brew_path=/usr/local/bin/brew
  else
    die "Homebrew was installed but could not be found"
  fi

  eval "$("$brew_path" shellenv)"
}

apt_package_is_available() {
  apt-cache show "$1" >/dev/null 2>&1
}

install_zoxide_fallback() {
  local installer

  command -v zoxide >/dev/null 2>&1 && return 0
  installer="$(mktemp "${TMPDIR:-/tmp}/zoxide-install.XXXXXX")"
  info "Installing zoxide from its upstream installer"

  if ! curl -fsSL https://raw.githubusercontent.com/ajeetdsouza/zoxide/main/install.sh -o "$installer"; then
    rm -f "$installer"
    die "could not download the zoxide installer"
  fi

  if ! bash "$installer"; then
    rm -f "$installer"
    die "could not install zoxide"
  fi
  rm -f "$installer"
}

install_fastfetch_fallback() {
  local architecture
  local asset_architecture
  local package_file

  command -v fastfetch >/dev/null 2>&1 && return 0
  architecture="$(dpkg --print-architecture)"

  case "$architecture" in
    amd64) asset_architecture=amd64 ;;
    arm64) asset_architecture=aarch64 ;;
    *)
      warn "Fastfetch is unavailable for Debian architecture: $architecture"
      return 0
      ;;
  esac

  package_file="$(mktemp "${TMPDIR:-/tmp}/fastfetch.XXXXXX.deb")"
  info "Installing Fastfetch from its latest upstream Debian package"

  if ! curl -fL \
    "https://github.com/fastfetch-cli/fastfetch/releases/latest/download/fastfetch-linux-${asset_architecture}-polyfilled.deb" \
    -o "$package_file"; then
    rm -f "$package_file"
    die "could not download Fastfetch"
  fi

  if ! run_privileged apt-get install -y "$package_file"; then
    rm -f "$package_file"
    die "could not install Fastfetch"
  fi
  rm -f "$package_file"
}

install_apt_packages() {
  local packages=(curl dnsutils git ncurses-bin ncurses-term neovim tmux zsh)

  info "Updating APT package metadata"
  run_privileged apt-get update

  if apt_package_is_available zoxide; then
    packages+=(zoxide)
  fi
  if apt_package_is_available fastfetch; then
    packages+=(fastfetch)
  fi

  info "Installing APT packages: ${packages[*]}"
  run_privileged apt-get install -y "${packages[@]}"
  install_zoxide_fallback
  install_fastfetch_fallback
}

install_pacman_packages() {
  local packages=(bind curl fastfetch git ncurses neovim tmux zoxide zsh)

  info "Updating Arch and installing packages: ${packages[*]}"
  run_privileged pacman -Syu --needed --noconfirm "${packages[@]}"
}

install_brew_packages() {
  local packages=(fastfetch git ncurses neovim tmux zoxide)

  install_homebrew
  info "Installing Homebrew packages: ${packages[*]}"
  brew install "${packages[@]}"
}

install_packages() {
  case "$PACKAGE_MANAGER" in
    apt) install_apt_packages ;;
    pacman) install_pacman_packages ;;
    brew) install_brew_packages ;;
  esac
}

install_neru_upstream() {
  local installer

  installer="$(mktemp "${TMPDIR:-/tmp}/neru-install.XXXXXX")"
  info "Installing Neru from its upstream installer"

  if ! curl -fsSL https://raw.githubusercontent.com/y3owk1n/neru/main/scripts/install.sh -o "$installer"; then
    rm -f "$installer"
    die "could not download the Neru installer"
  fi

  if ! bash "$installer" -y; then
    rm -f "$installer"
    die "could not install Neru"
  fi
  rm -f "$installer"
}

install_neru() {
  if [[ "$IS_WSL" == true ]]; then
    info "Skipping Neru inside WSL2; it needs a display server"
    return 0
  fi

  case "$PACKAGE_MANAGER" in
    brew)
      if brew list --cask y3owk1n/tap/neru >/dev/null 2>&1 || [[ -d /Applications/Neru.app ]]; then
        info "Neru is already installed"
      else
        info "Installing Neru from the Homebrew tap"
        brew install --cask y3owk1n/tap/neru
      fi
      ;;
    apt)
      info "Installing Neru runtime dependencies"
      run_privileged apt-get install -y \
        libcairo2-dev libwayland-dev libx11-dev libxtst-dev libxrandr-dev \
        libxrender-dev libxext-dev libxfixes-dev libxkbcommon-dev libei-dev \
        liboeffis-dev libfontconfig-dev libtesseract-dev tesseract-ocr-eng \
        libpipewire-0.3-dev wayland-protocols fonts-dejavu-core
      install_neru_upstream
      ;;
    pacman)
      info "Installing Neru runtime dependencies"
      run_privileged pacman -S --needed --noconfirm \
        cairo wayland libx11 libxtst libxrandr libxrender libxext libxfixes \
        libxkbcommon libei fontconfig tesseract tesseract-data-eng libpipewire \
        wayland-protocols ttf-dejavu
      install_neru_upstream
      ;;
  esac
}

install_herdr() {
  local herdr_bin

  if ! command -v herdr >/dev/null 2>&1; then
    info "Installing Herdr"
    if ! curl -fsSL https://herdr.dev/install.sh | sh; then
      die "could not install Herdr"
    fi
  fi

  herdr_bin="$(command -v herdr || true)"
  [[ -n "$herdr_bin" ]] || die "Herdr was installed but could not be found"

  if [[ -d "$HOME/.config/herdr/plugins/config/emanuel2718.herdscope" ]]; then
    info "Herdscope plugin already installed; leaving it unchanged"
    return 0
  fi

  info "Installing the Herdscope plugin"
  if ! "$herdr_bin" plugin install --yes emanuel2718/herdscope; then
    die "could not install the Herdscope plugin"
  fi
}

install_ghostty_terminfo() {
  local infocmp_command=infocmp
  local tic_command=tic
  local ncurses_prefix

  if infocmp -x xterm-ghostty >/dev/null 2>&1; then
    info "Ghostty terminfo is already available"
    return 0
  fi

  if [[ "$PACKAGE_MANAGER" == brew ]]; then
    ncurses_prefix="$(brew --prefix ncurses)"
    infocmp_command="$ncurses_prefix/bin/infocmp"
    tic_command="$ncurses_prefix/bin/tic"
  fi

  if [[ ! -x "$(command -v "$infocmp_command" 2>/dev/null || true)" ]] ||
    [[ ! -x "$(command -v "$tic_command" 2>/dev/null || true)" ]]; then
    warn "Cannot install Ghostty terminfo because infocmp or tic is unavailable"
    return 0
  fi

  if ! "$infocmp_command" -x ghostty >/dev/null 2>&1; then
    warn "No Ghostty terminfo source is available; Zsh will use xterm-256color over SSH"
    return 0
  fi

  info "Installing the xterm-ghostty terminfo entry"
  mkdir -p "$HOME/.terminfo"
  if ! "$infocmp_command" -x ghostty |
    sed 's/^ghostty|/xterm-ghostty|ghostty|/' |
    "$tic_command" -x -o "$HOME/.terminfo" -; then
    warn "Could not install xterm-ghostty terminfo; Zsh will use xterm-256color over SSH"
  fi
}

backup_path() {
  local destination="$1"
  local relative_path
  local backup_destination

  if [[ -z "$BACKUP_DIR" ]]; then
    BACKUP_DIR="$BACKUP_ROOT/$(date +%Y%m%d-%H%M%S)-$$"
  fi

  relative_path="${destination#"$HOME"/}"
  backup_destination="$BACKUP_DIR/$relative_path"
  LAST_BACKUP_DESTINATION="$backup_destination"

  mkdir -p "$(dirname "$backup_destination")"
  mv "$destination" "$backup_destination"
  info "Backed up $destination to $backup_destination"
}

clone_repository() {
  local name="$1"
  local url="$2"
  local destination="$3"
  local marker="$4"
  local temporary_directory

  if [[ -f "$destination/$marker" ]]; then
    info "$name already exists; leaving it unchanged"
    return 0
  fi

  if [[ -e "$destination" || -L "$destination" ]]; then
    warn "$name is incomplete; backing it up before reinstalling"
    backup_path "$destination"
  fi

  temporary_directory="$(mktemp -d "${destination}.tmp.XXXXXX")"
  info "Installing $name"

  if ! git clone --depth=1 "$url" "$temporary_directory"; then
    rm -rf "$temporary_directory"
    die "could not clone $name"
  fi

  if [[ ! -f "$temporary_directory/$marker" ]]; then
    rm -rf "$temporary_directory"
    die "the cloned $name repository is incomplete"
  fi

  if ! mv "$temporary_directory" "$destination"; then
    rm -rf "$temporary_directory"
    die "could not install $name"
  fi
}

install_oh_my_zsh() {
  clone_repository "Oh My Zsh" \
    https://github.com/ohmyzsh/ohmyzsh.git \
    "$HOME/.oh-my-zsh" \
    oh-my-zsh.sh
}

install_nvm() {
  clone_repository "NVM" \
    https://github.com/nvm-sh/nvm.git \
    "$HOME/.nvm" \
    nvm.sh
}

install_node_and_pnpm() {
  export NVM_DIR="$HOME/.nvm"

  # nvm refuses to load or activate versions when ~/.npmrc sets a custom
  # prefix or globalconfig, so strip those keys (backing up the original
  # once) before sourcing nvm.
  local npmrc="${HOME}/.npmrc"
  if [[ -f "$npmrc" ]] &&
    grep -qE '^[[:space:]]*(prefix|globalconfig)([[:space:]]|=)' "$npmrc"; then
    info "~/.npmrc sets a prefix/globalconfig that conflicts with nvm; removing those keys"
    cp "$npmrc" "${npmrc}.dotfiles.bak"
    grep -vE '^[[:space:]]*(prefix|globalconfig)([[:space:]]|=)' "$npmrc" > "${npmrc}.tmp" || true
    mv "${npmrc}.tmp" "$npmrc"
  fi

  set +eu
  # shellcheck source=/dev/null
  if ! source "$NVM_DIR/nvm.sh"; then
    set -eu
    die "could not load NVM"
  fi

  info "Installing the latest Node.js LTS release"
  if ! nvm install --lts --latest-npm; then
    set -eu
    die "could not install Node.js"
  fi
  if ! nvm alias default 'lts/*' || ! nvm use default; then
    set -eu
    die "could not activate the default Node.js release"
  fi

  info "Installing pnpm"
  if ! npm install --global pnpm@latest; then
    set -eu
    die "could not install pnpm"
  fi
  set -eu
}

link_file() {
  local source_relative="$1"
  local destination_relative="$2"
  local source="$SCRIPT_DIR/$source_relative"
  local destination="$HOME/$destination_relative"
  local temporary_link="${destination}.dotfiles.$$"
  local destination_was_backed_up=false

  [[ -e "$source" ]] || die "missing source file: $source"

  if [[ -L "$destination" ]] && [[ "$(readlink "$destination")" == "$source" ]]; then
    info "Already linked: $destination"
    return 0
  fi

  mkdir -p "$(dirname "$destination")"
  [[ ! -e "$temporary_link" && ! -L "$temporary_link" ]] || die "temporary link already exists: $temporary_link"
  ln -s "$source" "$temporary_link"

  if [[ -e "$destination" || -L "$destination" ]]; then
    backup_path "$destination"
    destination_was_backed_up=true
  fi

  if ! mv "$temporary_link" "$destination"; then
    if [[ "$destination_was_backed_up" == true ]]; then
      if ! mv "$LAST_BACKUP_DESTINATION" "$destination"; then
        warn "Could not restore the backup at $LAST_BACKUP_DESTINATION"
      fi
    fi
    die "could not install link: $destination"
  fi
  info "Linked $destination"
}

link_dotfiles() {
  link_file .zshrc .zshrc
  link_file .tmux.conf .tmux.conf

  if [[ "$IS_WSL" == true ]]; then
    info "Skipping native GUI configuration links inside WSL2"
  else
    link_file zed.settings.json .config/zed/settings.json
    link_file ghostty.config .config/ghostty/config
    link_file neru.toml .config/neru/config.toml
    link_file herdr.toml .config/herdr/config.toml
  fi

  if [[ "$PACKAGE_MANAGER" == brew ]]; then
    link_file kanata.kbd .config/kanata/kanata.kbd
  fi
}

install_yorha_themes() {
  # The YoRHa (NieR) palettes used by Zed, Ghostty, and VS Code. The settings
  # files reference the theme names; these are the palettes themselves.
  # On the Windows host these configs are copied instead of linked; see
  # windows/apply.ps1 and the "Windows Host" section of README.md.
  if [[ "$IS_WSL" == true ]]; then
    info "Skipping YoRHa GUI theme links inside WSL2"
    return 0
  fi

  link_file themes/zed/yorha.json .config/zed/themes/yorha.json
  link_file themes/zed/everforest.json .config/zed/themes/everforest.json
  link_file themes/zed/oled.json .config/zed/themes/oled.json
  link_file themes/ghostty/yorha .config/ghostty/themes/yorha
  link_file themes/ghostty/yorha-dark .config/ghostty/themes/yorha-dark
  link_file themes/ghostty/yorha-oled .config/ghostty/themes/yorha-oled
  link_file themes/ghostty/yorha-light-v2 .config/ghostty/themes/yorha-light-v2
  link_file themes/ghostty/yorha-dark-v2 .config/ghostty/themes/yorha-dark-v2
  link_file themes/ghostty/yorha-oled-v2 .config/ghostty/themes/yorha-oled-v2
  link_file themes/ghostty/oxocarbon-oled .config/ghostty/themes/oxocarbon-oled
  # OpenCode reads custom themes from ~/.config/opencode/themes/*.json (V1 format,
  # auto-migrated by opencode v2). Regenerate with themes/opencode/gen-themes.py.
  if [[ -d "$SCRIPT_DIR/themes/opencode" ]]; then
    local theme_json
    for theme_json in "$SCRIPT_DIR"/themes/opencode/*.json; do
      [[ -e "$theme_json" ]] || continue
      link_file "themes/opencode/$(basename "$theme_json")" ".config/opencode/themes/$(basename "$theme_json")"
    done
  fi
  link_file bin/change-theme .local/bin/change-theme

  if command -v code >/dev/null 2>&1; then
    info "Installing the YoRHa VS Code theme extension"
    if ! code --install-extension "$SCRIPT_DIR"/themes/vscode/yorha-*.vsix; then
      warn "Could not install the YoRHa VS Code theme extension"
    fi
    if command -v python3 >/dev/null 2>&1 && [[ -f "$SCRIPT_DIR/themes/catalog.json" ]]; then
      local ext
      while IFS= read -r ext; do
        [[ -n "$ext" ]] || continue
        info "Installing VS Code theme extension: $ext"
        if ! code --install-extension "$ext"; then
          warn "Could not install VS Code extension: $ext"
        fi
      done < <(python3 -c 'import json, sys; print("\n".join(json.load(open(sys.argv[1])).get("vscodeExtensions", [])))' "$SCRIPT_DIR/themes/catalog.json")
    fi
  else
    warn "VS Code CLI not found; skipping VS Code theme extensions"
  fi
}

set_default_shell() {
  local zsh_path
  zsh_path="$(command -v zsh || true)"
  [[ -n "$zsh_path" ]] || die "zsh was installed but could not be found"

  if [[ "${SHELL:-}" == "$zsh_path" ]]; then
    info "zsh is already the default shell"
    return 0
  fi

  info "Setting zsh as the default shell"
  if [[ "${EUID}" -eq 0 ]]; then
    chsh -s "$zsh_path" "$USER"
  else
    # Non-root chsh authenticates via PAM with the user's own password,
    # which fails on accounts with a locked or empty password; sudo works.
    run_privileged chsh -s "$zsh_path" "$USER"
  fi
}

configure_herdr_default_shell() {
  # Herdr falls back to $SHELL when terminal.default_shell is empty, and some
  # environments export SHELL=/bin/bash, silently dropping Oh My Zsh from new
  # panes. Pin the setting to this machine's actual zsh (Homebrew uses a
  # different prefix than apt/pacman).
  if [[ "$IS_WSL" == true ]]; then
    return 0
  fi

  local zsh_path config_file
  zsh_path="$(command -v zsh || true)"
  [[ -n "$zsh_path" ]] || die "zsh was installed but could not be found"

  config_file="$SCRIPT_DIR/herdr.toml"
  [[ -f "$config_file" ]] || die "missing source file: $config_file"

  if grep -qxF "default_shell = \"${zsh_path}\"" "$config_file"; then
    info "Herdr default shell is already set to $zsh_path"
    return 0
  fi

  if grep -qE '^default_shell[[:space:]]*=' "$config_file"; then
    sed -i.bak -E "s|^default_shell[[:space:]]*=.*|default_shell = \"${zsh_path}\"|" "$config_file"
    rm -f "${config_file}.bak"
  else
    printf '\n[terminal]\ndefault_shell = "%s"\n' "$zsh_path" >> "$config_file"
  fi
  info "Set Herdr default shell to $zsh_path"
}

main() {
  detect_platform
  info "Using package manager: $PACKAGE_MANAGER"
  [[ "$IS_WSL" == true ]] && info "Detected WSL2"

  install_packages
  install_neru
  install_ghostty_terminfo
  install_herdr
  configure_herdr_default_shell
  install_oh_my_zsh
  install_nvm
  install_node_and_pnpm
  link_dotfiles
  install_yorha_themes
  set_default_shell

  info "Installation complete"
  info "Start a new terminal or run: exec zsh"
}

main "$@"
