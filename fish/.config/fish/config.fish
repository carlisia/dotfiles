# The following lines were added by Docker Desktop to add commands to your PATH.
export PATH="$PATH:/Users/carlisiacampos/.docker/bin"
# End of Docker Desktop section.

# Theme: run `fish_config theme save dracula` to set Dracula colors

# Shell
set -gx SHELL /opt/homebrew/bin/fish
ulimit -n 2560 # 10x default - more file descriptors for heavy tooling
# XDG
set -gx XDG_CONFIG_HOME $HOME/.config
# CDPATH, for fish alone: exported, it breaks `cd folder` in every sh script
set -gu CDPATH $XDG_CONFIG_HOME # magic!

# Editor
set -gx EDITOR nvim
set -gx VISUAL $EDITOR
set -gx SUDO_EDITOR $EDITOR

set -gx CLAUDE_CODE_DISABLE_EXPERIMENTAL_BETAS 1

# GPG
set -gx GPG_TTY (tty)

# Projects
set -gx PROJECTS $HOME/code/src/github.com
set -gx VAULT_MAIN $SECOND_BRAIN
set -gx VAULT_DEV $SECOND_BRAIN/DEV

# Work-specific env vars (TELEPORT_USER, AWS_PROFILE, etc.)
# loaded from conf.d/work-private.fish (not tracked by git)

# Path
set -x fish_user_paths
fish_add_path $HOME
fish_add_path $HOME/.local/bin
fish_add_path /opt/homebrew/bin
# GNU coreutils, deliberately AFTER /usr/bin so BSD tools win by default.
# --append --path appends to $PATH itself; plain --append only appends within
# $fish_user_paths, which is prepended to $PATH wholesale and would still shadow
# /usr/bin. Reason: firstmate branches on `uname = Darwin` and then calls BSD
# `stat -f`; with GNU stat ahead on PATH that reads -f as --file-system and
# returns filesystem text instead of an mtime. GNU versions stay available under
# their g-prefixed names in /opt/homebrew/bin: gdate, gstat, gls, gsort, etc.
# So GNU date math is `gdate -d ...`, not `date -d ...`.
fish_add_path --append --path /opt/homebrew/opt/coreutils/libexec/gnubin
fish_add_path /usr/local/bin

# Go
set -x GOPATH ~/code
set -x GOBIN $GOPATH/bin
fish_add_path $GOPATH $GOBIN

# Rust
fish_add_path $HOME/.cargo/bin

# Lean 4
fish_add_path $HOME/.elan/bin

fish_add_path /Applications/Obsidian.app/Contents/MacOS

# Teleport
fish_add_path ~/code/src/github.com/gravitational/cloud/tc/cmd/tc

# Fish
set fish_greeting
function fish_user_key_bindings
    fish_vi_key_bindings
    commandline -f forward-char # Enters insert mode by default
end

# shortcut s/command rm/\rm
function \rm --wraps=command
    command rm $argv
end

# Starship prompt
starship init fish | source

# direnv - auto-load .envrc files
if type -q direnv
    direnv hook fish | source
end

# Editor
alias vim nvim
alias vi nvim
alias v nvim

# ----- aliases
# Git
alias g="git status -sb"
# ga/gu with no args act on the whole tree (.), otherwise on the given paths
function ga --wraps='git add'
    set -q argv[1]; or set argv .
    git add $argv
end
alias gc="git commit -m"
alias gac="git add . && git commit -m"
alias gp="git push"
function gu --wraps='git restore --staged'
    set -q argv[1]; or set argv .
    git restore --staged $argv
end
alias lg="lazygit"
alias s="git add . && git stash"
alias ggsl "git shortlog --summary --numbered"
alias gr="git reset"

# Visual Studio Code – path escape
alias code="/Applications/Visual\ Studio\ Code.app/Contents/Resources/app/bin/code"

# Python & pip
alias python="python3"
alias pip="pip3"

alias vl="nvim leetcode.nvim"

# Tools
alias j="z" #jethrokuan/z (jump to projects)
alias zz="zellij"
alias th="treehouse" # pooled git worktrees
alias rm='echo "🧨 NOT REMOVED! Use `trash` or, for permanent deletion, `\rm`."; false'
alias hh="history"
alias sc="source ~/.config/fish/config.fish"
alias ti="terraform init"
alias te='eval "$(dtctl terraform env)"'
alias ts="tailscale"

# LLM
alias c='claude --disallowedTools "Bash(git commit *)"'

# Kubernetes
alias k="kubectl"

# bat
alias cat='bat'
alias less='bat'
# alias head='bat --line-range :10'
function head --wraps='bat'
    bat --line-range :$argv[1]
end
alias btail='bat --line-range -10:'
alias batdiff='git diff --name-only | xargs bat'

# ----- aliases teleport
alias dteleport '~/code/src/github.com/gravitational/teleport/build/teleport'
alias dtsh 'TELEPORT_TOOLS_VERSION=off ~/code/src/github.com/gravitational/teleport/build/tsh'
alias dtctl '~/code/src/github.com/gravitational/teleport/build/tctl'
alias dtbot '~/code/src/github.com/gravitational/teleport/build/tbot'

#previewer for fzf:
set -x FZF_DEFAULT_OPTS '--preview "bat --style=numbers --color=always --line-range :500 {}"'
# fzf keybindings (all right-hand friendly)
# Ctrl+H = history, Ctrl+O = files, Ctrl+L = git log
# Ctrl+S = git status, Ctrl+V = variables, Ctrl+P = processes
fzf_configure_bindings --history=\ch --directory=\co --git_log=\cl --git_status=\cs --variables=\cv --processes=\cp

# ----- abbr

# Kubernetes
abbr kk kubectl
abbr kkgp "kubectl get pods"
abbr kkgn "kubectl get nodes"
abbr kkgd "kubectl get deploy"
abbr kkgr "kubectl get rs"
abbr kkgs "kubectl get ns"

abbr kkpka "pbpaste | kubectl apply -f-"
abbr kkpkr "pbpaste | kubectl delete -f-"

# Eza – enhanced ls alternatives
if type -q eza
    # A function rather than an abbr, so `ll` is eza however the line reaches fish:
    # an abbr expands only in the line editor, and fish's own `ll` (ls -lh) runs
    # otherwise.
    function ll --wraps=eza --description 'eza long list'
        eza -l -a --icons=auto $argv
    end
    # ll plus directory sizes: --total-size walks every directory's whole tree to sum
    # its contents, so it slows down as the trees under it grow.
    function lls --wraps=eza --description 'eza long list with directory sizes'
        eza -l -a --icons=auto --total-size $argv
    end
    abbr llt "eza -l -a --icons --tree"
end

# Added by Antigravity
fish_add_path /Users/carlisiacampos/.antigravity/antigravity/bin
