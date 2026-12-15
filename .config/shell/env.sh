#
# Shared env for every shell.
#

# PATH and HOMEs
add_path() {
    case ":$PATH:" in
        *":$1:"*) ;;
        *) PATH="$1:$PATH" ;;
    esac
}

export PROTO_HOME="$HOME/.proto"
export PNPM_HOME="$HOME/.local/share/pnpm"
export GOPATH="$HOME/.go"

add_path "$PROTO_HOME/shims"
add_path "$PROTO_HOME/bin"
add_path "$PNPM_HOME/bin"
add_path "$HOME/.local/bin"
add_path "$HOME/.bin"
add_path "$GOPATH/bin"

export PATH

# Defaults
: "${EDITOR:=nano}"
: "${VISUAL:=nano}"
: "${PAGER:=less}"
: "${LANG:=en_US.UTF-8}"
export EDITOR VISUAL PAGER LANG

# Upgrade age warning
: "${DOTFILES_UPGRADE_MAX_AGE_HOURS:=48}"

# LESS
: "${LESS:=-g -i -M -R -S -w -X -z-4}"
export LESS

if [ -z "${LESSOPEN:-}" ]; then
    if command -v lesspipe >/dev/null 2>&1; then
        LESSOPEN='| /usr/bin/env lesspipe %s 2>&-'
        export LESSOPEN
    elif command -v lesspipe.sh >/dev/null 2>&1; then
        LESSOPEN='| /usr/bin/env lesspipe.sh %s 2>&-'
        export LESSOPEN
    fi
fi

# Platform .envs
os="$(uname -s)"

case "$os" in
    Darwin) DOTFILES="$HOME/.dotfiles" ;;
    *)      DOTFILES="$HOME/.dotfiles" ;;
esac
export DOTFILES

for f in "$HOME/.config/shell/env.$os.sh" "$HOME/.config/shell/env.local.sh"; do
    if [ -f "$f" ]; then
        . "$f"
    fi
done

# Rust/Cargo
if [ -f "$HOME/.cargo/env" ]; then
    . "$HOME/.cargo/env"
fi

# Finalise
unset -f add_path

# Warn in interactive shells when the dotfiles have not been upgraded recently.

case $- in
    *i*)
        dotfiles_stamp="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/last-upgrade.$os"
        dotfiles_max_hours="$DOTFILES_UPGRADE_MAX_AGE_HOURS"

        case "$dotfiles_max_hours" in
            ''|*[!0-9]*) dotfiles_max_hours=48 ;;
        esac

        dotfiles_last=
        if [ -r "$dotfiles_stamp" ]; then
            dotfiles_last="$(cat "$dotfiles_stamp" 2>/dev/null)" || dotfiles_last=
        fi

        case "$dotfiles_last" in
            ''|*[!0-9]*) dotfiles_last= ;;
        esac

        if [ -z "$dotfiles_last" ]; then
            printf 'warning: dotfiles have not been upgraded on this machine; run upgrade\n' >&2
        else
            dotfiles_age=$(( $(date +%s) - dotfiles_last ))

            if [ "$dotfiles_age" -gt $(( dotfiles_max_hours * 3600 )) ]; then
                if [ "$dotfiles_age" -ge 86400 ]; then
                    printf 'warning: dotfiles were last upgraded %s day(s) ago; run upgrade\n' \
                        "$(( dotfiles_age / 86400 ))" >&2
                else
                    printf 'warning: dotfiles were last upgraded %s hour(s) ago; run upgrade\n' \
                        "$(( dotfiles_age / 3600 ))" >&2
                fi
            fi
        fi

        unset dotfiles_stamp dotfiles_max_hours dotfiles_last dotfiles_age
        ;;
esac
