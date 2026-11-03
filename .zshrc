# If you come from bash you might have to change your $PATH.
# export PATH=$HOME/bin:$HOME/.local/bin:/usr/local/bin:$PATH

if [[ -x /opt/homebrew/bin/brew ]]; then
  eval "$(/opt/homebrew/bin/brew shellenv)"
elif [[ -x /usr/local/bin/brew ]]; then
  eval "$(/usr/local/bin/brew shellenv)"
fi

if [[ "${TERM:-}" == xterm-ghostty ]] && ! infocmp -x xterm-ghostty >/dev/null 2>&1; then
  export TERM=xterm-256color
fi

# Path to your Oh My Zsh installation.
export ZSH="$HOME/.oh-my-zsh"

# Set name of the theme to load --- if set to "random", it will
# load a random theme each time Oh My Zsh is loaded, in which case,
# to know which specific one was loaded, run: echo $RANDOM_THEME
# See https://github.com/ohmyzsh/ohmyzsh/wiki/Themes
ZSH_THEME="robbyrussell"
# ZSH_THEME="crunch"
# ZSH_THEME="arrow"

# Set list of themes to pick from when loading at random
# Setting this variable when ZSH_THEME=random will cause zsh to load
# a theme from this variable instead of looking in $ZSH/themes/
# If set to an empty array, this variable will have no effect.
# ZSH_THEME_RANDOM_CANDIDATES=( "robbyrussell" "agnoster" )

# Uncomment the following line to use case-sensitive completion.
# CASE_SENSITIVE="true"

# Uncomment the following line to use hyphen-insensitive completion.
# Case-sensitive completion must be off. _ and - will be interchangeable.
# HYPHEN_INSENSITIVE="true"

# Uncomment one of the following lines to change the auto-update behavior
# zstyle '' mode disabled  # disable automatic updates
# zstyle ':omz:update' mode auto      # update automatically without asking
# zstyle ':omz:update' mode reminder  # just remind me to update when it's time

# Uncomment the following line to change how often to auto-update (in days).
# zstyle ':omz:update' frequency 13

# Uncomment the following line if pasting URLs and other text is messed up.
# DISABLE_MAGIC_FUNCTIONS="true"

# Uncomment the following line to disable colors in ls.
# DISABLE_LS_COLORS="true"

# Uncomment the following line to disable auto-setting terminal title.
# DISABLE_AUTO_TITLE="true"

# Uncomment the following line to enable command auto-correction.
# ENABLE_CORRECTION="true"

# Uncomment the following line to display red dots whilst waiting for completion.
# You can also set it to another string to have that shown instead of the default red dots.
# e.g. COMPLETION_WAITING_DOTS="%F{yellow}waiting...%f"
# Caution: this setting can cause issues with multiline prompts in zsh < 5.7.1 (see #5765)
# COMPLETION_WAITING_DOTS="true"

# Uncomment the following line if you want to disable marking untracked files
# under VCS as dirty. This makes repository status check for large repositories
# much, much faster.
# DISABLE_UNTRACKED_FILES_DIRTY="true"

# Uncomment the following line if you want to change the command execution time
# stamp shown in the history command output.
# You can set one of the optional three formats:
# "mm/dd/yyyy"|"dd.mm.yyyy"|"yyyy-mm-dd"
# or set a custom format using the strftime function format specifications,
# see 'man strftime' for details.
# HIST_STAMPS="mm/dd/yyyy"

# Would you like to use another custom folder than $ZSH/custom?
# ZSH_CUSTOM=/path/to/new-custom-folder

# Which plugins would you like to load?
# Standard plugins can be found in $ZSH/plugins/
# Custom plugins may be added to $ZSH_CUSTOM/plugins/
# Example format: plugins=(rails git textmate ruby lighthouse)
# Add wisely, as too many plugins slow down shell startup.
plugins=(git)

if [[ -r "$ZSH/oh-my-zsh.sh" ]]; then
  source "$ZSH/oh-my-zsh.sh"
fi

# User configuration

# export MANPATH="/usr/local/man:$MANPATH"

# You may need to manually set your language environment
# export LANG=en_US.UTF-8

# Preferred editor for local and remote sessions
# if [[ -n $SSH_CONNECTION ]]; then
#   export EDITOR='vim'
# else
#   export EDITOR='nvim'
# fi
#
if command -v nvim >/dev/null 2>&1; then
  export EDITOR='nvim'
  alias vim='nvim'
elif command -v vim >/dev/null 2>&1; then
  export EDITOR='vim'
elif command -v vi >/dev/null 2>&1; then
  export EDITOR='vi'
fi
# Compilation flags
# export ARCHFLAGS="-arch $(uname -m)"

# Set personal aliases, overriding those provided by Oh My Zsh libs,
# plugins, and themes. Aliases can be placed here, though Oh My Zsh
# users are encouraged to define aliases within a top-level file in
# the $ZSH_CUSTOM folder, with .zsh extension. Examples:
# - $ZSH_CUSTOM/aliases.zsh
# - $ZSH_CUSTOM/macos.zsh
# For a full list of active aliases, run `alias`.
#
# Example aliases
# alias zshconfig="mate ~/.zshrc"
# alias ohmyzsh="mate ~/.oh-my-zsh"


alias src="source ~/.zshrc"
alias vrc="$EDITOR ~/.zshrc"
alias search="history | grep"
alias trc="tmux source ~/.tmux.conf"
alias vtrc="$EDITOR ~/.tmux.conf"
alias myip="dig +short txt ch whoami.cloudflare @1.0.0.1"

if [[ "$OSTYPE" == darwin* ]] && command -v launchctl >/dev/null 2>&1; then
  alias krc="sudo launchctl kickstart -k system/com.kanata.remap"
fi

if [[ -e "$HOME/.config/kanata/kanata.kbd" ]]; then
  alias ktrc="$EDITOR ~/.config/kanata/kanata.kbd"
fi

if [[ -e "$HOME/.config/ghostty/config" ]]; then
  alias grc="$EDITOR ~/.config/ghostty/config"
fi

if command -v fastfetch >/dev/null 2>&1; then
  alias btw="fastfetch"
elif command -v neofetch >/dev/null 2>&1; then
  alias btw="neofetch 2> /dev/null"
fi

case "$(uname -r)" in
  *[Mm]icrosoft*|*WSL*)
    export WHOME="${WHOME:-$HOME}"
    alias gohome='cd "$WHOME"'
    ;;
esac

export NVM_DIR="$HOME/.nvm"
[ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"  # This loads nvm
[ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"  # This loads nvm bash_completion

# Auto-switch node version from .nvmrc (only where nvm is installed).
if (( $+functions[nvm_find_nvmrc] )); then
  autoload -U add-zsh-hook

  load-nvmrc() {
    local nvmrc_path
    nvmrc_path="$(nvm_find_nvmrc)"

    if [ -n "$nvmrc_path" ]; then
      local nvmrc_node_version
      nvmrc_node_version=$(nvm version "$(cat "${nvmrc_path}")")

      if [ "$nvmrc_node_version" = "N/A" ]; then
        nvm install
      elif [ "$nvmrc_node_version" != "$(nvm version)" ]; then
        nvm use
      fi
    elif [ -n "$(PWD=$OLDPWD nvm_find_nvmrc)" ]; then
      local default_version
      default_version=$(nvm version default)
      if [ "$default_version" != "N/A" ] && [ "$(nvm version)" != "$default_version" ]; then
        echo "Reverting to nvm default version"
        nvm use default
      fi
    fi
  }

  add-zsh-hook chpwd load-nvmrc
  load-nvmrc
fi

export GOPATH="${GOPATH:-$HOME/go}"
export PATH="$GOPATH/bin:$HOME/.local/bin:$PATH"
if [[ -n "${GOROOT:-}" && -d "$GOROOT/bin" ]]; then
  export PATH="$GOROOT/bin:$PATH"
fi

if command -v zoxide >/dev/null 2>&1; then
  eval "$(zoxide init zsh)"
fi

# opencode
export PATH=/home/lork/.opencode/bin:$PATH

export PATH="$HOME/bin:$PATH"

# pyenv (only where installed). `pyenv rehash` locks $PYENV_ROOT/shims/.pyenv-shim;
# a rehash killed mid-run (e.g. a terminal closed during startup) leaves that
# lock behind, and every later rehash waits 60s on it before failing. So:
# - init with --no-rehash: shell startup never takes the lock (pyenv still
#   rehashes after `pyenv install` and pip installs; run `pyenv rehash` by hand
#   otherwise);
# - drop the lock if it is older than 60s, which is past pyenv's own wait limit
#   and so can only be stale; this keeps manual rehashes from hanging.
if [[ -x "${PYENV_ROOT:-$HOME/.pyenv}/bin/pyenv" ]] || command -v pyenv >/dev/null 2>&1; then
  export PYENV_ROOT="${PYENV_ROOT:-$HOME/.pyenv}"
  [[ -d "$PYENV_ROOT/bin" ]] && export PATH="$PYENV_ROOT/bin:$PATH"
  _pyenv_stale_lock=("$PYENV_ROOT"/shims/.pyenv-shim(N.ms+60))
  (( ${#_pyenv_stale_lock} )) && rm -f -- "${_pyenv_stale_lock[@]}"
  unset _pyenv_stale_lock
  eval "$(pyenv init - --no-rehash zsh)"
fi

# Claude Code: pick the ANSI theme matching macOS appearance at launch, so its UI
# renders through Ghostty's yorha / yorha-dark palette (settings.json pins
# light-ansi; "auto" would switch to Claude's own truecolor themes instead).
# Skipped when you pass --settings yourself.
if [[ "$OSTYPE" == darwin* ]]; then
  claude() {
    if (( ${@[(I)--settings*]} )); then
      command claude "$@"
      return
    fi
    local theme=light-ansi
    [[ "$(defaults read -g AppleInterfaceStyle 2>/dev/null)" == Dark ]] && theme=dark-ansi
    command claude --settings "{\"theme\":\"$theme\"}" "$@"
  }
fi

# bun completions
[ -s "/home/lork/.bun/_bun" ] && source "/home/lork/.bun/_bun"

# bun
export BUN_INSTALL="$HOME/.bun"
export PATH="$BUN_INSTALL/bin:$PATH"
