#
# ~/.profile: fallback for login shells (not zsh nor bash)
#

#umask 022

# if running bash, include .bashrc
if [ -n "$BASH_VERSION" ]; then
    if [ -f "$HOME/.bashrc" ]; then
	. "$HOME/.bashrc"
    fi
fi

# idempotent env inclusion for non-zsh shells
if [ -f "$HOME/.config/shell/env.sh" ] ; then
    . "$HOME/.config/shell/env.sh"
fi
