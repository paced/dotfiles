#!/usr/bin/env bash

#
# This script clones or fast-forwards the repository into ~/.dotfiles.
#

set -euo pipefail

# Follow symlinks, so this also works when invoked as ~/.bin/dots-clone.
self="${BASH_SOURCE[0]}"
while [ -L "$self" ]; do
    target="$(readlink "$self")"
    case "$target" in
        /*) self="$target" ;;
        *)  self="$(dirname "$self")/$target" ;;
    esac
done
script_dir="$(cd "$(dirname "$self")" && pwd -P)"
. "$script_dir/libs/common.sh"
. "$script_dir/libs/config.sh"

repo_url="${DOTFILES_REPO:-https://github.com/paced/dotfiles.git}"

dest="$home/.dotfiles"

handle_bespoke_clone() {
    local url="$1" dir="$2"

    if ! dotconfig_ensure_repo "$url" "$dir"; then
        warn "skipping bespoke repository $url"
        return 0
    fi

    if dotconfig_is_local_source "$url"; then
        return 0
    fi

    if [ -x "$dir/meta/scripts/clone.sh" ]; then
        "$dir/meta/scripts/clone.sh"
    else
        warn "$(show "$dir") has no executable meta/scripts/clone.sh"
    fi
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

# Clone configured bespoke repositories and run their clone scripts after this repository's.

for_each_bespoke_repo "$dest" handle_bespoke_clone

printf 'done: %s\n' "$dest"
