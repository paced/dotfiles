#
# Linux-exclusive env additions:
#

# Set SSH_AUTH_SOCK to the correct socket
#
# This is primarily meant to allow persisting SSH key passphrases across restarts.
_sock="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/openssh_agent"
[ -S "$_sock" ] && export SSH_AUTH_SOCK="$_sock"

# Upgrade script
upgrade() {
    if command -v dots-check >/dev/null 2>&1; then
        dots-check
    fi

    if [ -x "${DOTFILES:-}/meta/scripts/upgrade.sh" ]; then
        "${DOTFILES}/meta/scripts/upgrade.sh" || return
    fi

    if command -v dots-link >/dev/null 2>&1; then
        dots-link
    fi

    if command -v apt >/dev/null 2>&1; then
        sudo apt update && sudo apt upgrade --yes && sudo apt autoremove --yes || return
    fi

    if command -v gup >/dev/null 2>&1; then
        gup update
    fi

    if command -v dots-check >/dev/null 2>&1; then
        dots-check
    fi
}
