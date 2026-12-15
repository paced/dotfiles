#
# Linux-exclusive env additions:
#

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
