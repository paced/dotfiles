#!/usr/bin/env bash

#
# This script clones or fast-forwards the repository into ~/.dotfiles.
#

set -euo pipefail

repo_url="${DOTFILES_REPO:-https://github.com/paced/dotfiles.git}"

dest="$HOME/.dotfiles"

die() {
    printf 'error: %s\n' "$*" >&2
    exit 1
}

# Clone in-place or fast-forward if existing repo is there.

if [ -d "$dest/.git" ]; then
    printf 'updating existing checkout at %s\n' "$dest"

    origin="$(git -C "$dest" remote get-url origin)"
    if [ "$origin" != "$repo_url" ]; then
        die "$dest tracks $origin, expected $repo_url; fix its origin and re-run"
    fi

    git -C "$dest" fetch --prune origin
    git -C "$dest" pull --ff-only
elif [ -e "$dest" ]; then
    die "$dest exists but is not a git checkout; move it aside and re-run"
else
    printf 'cloning %s into %s\n' "$repo_url" "$dest"
    git clone "$repo_url" "$dest"
fi

printf 'done: %s\n' "$dest"
