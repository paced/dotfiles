#
# macOS-specific additions:
#

: "${BROWSER:=open}"
export BROWSER

# Homebrew and MacPorts
#
# Added in reverse so the resulting order matches what Prezto's zprofile used to prepend.
for d in /opt/local/sbin /opt/local/bin /opt/homebrew/sbin /opt/homebrew/bin; do
    if [ -d "$d" ]; then
        add_path "$d"
    fi
done

export HOMEBREW_AUTO_UPDATE_SECS=86400
export HOMEBREW_NO_UPGRADE_AUTO_UPDATES_CASKS=1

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

    if command -v brew >/dev/null 2>&1; then
        brew update && brew upgrade && brew cleanup || return

        if command -v mas >/dev/null 2>&1; then
            mas upgrade || return
        fi

        brew doctor || return
    fi

    if command -v gup >/dev/null 2>&1; then
        gup update
    fi

    if command -v dots-check >/dev/null 2>&1; then
        dots-check
    fi
}
