#!/usr/bin/env bash

#
# Best-effort upgrade of the dotfiles repository.
#

set -euo pipefail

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
. "$script_dir/libs/software.sh"

log_dir="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles"
if [ -n "${DOTFILES_UPGRADE_LOG:-}" ]; then
    log_file="$DOTFILES_UPGRADE_LOG"
else
    log_file="$log_dir/upgrade.log"
fi
mkdir -p "$(dirname "$log_file")"

# Start every upgrade with a fresh log so the file never grows without bound.

rm -f "$log_file"

stamp_file="$log_dir/last-upgrade.$(uname -s)"

mark_upgraded() {
    date +%s >"$stamp_file"
}

branch="$(git -C "$repo" symbolic-ref --quiet --short HEAD || true)"
if [ -z "$branch" ]; then
    error "not on a branch; nothing to upgrade"

    exit 1
fi

stash_sha=

reapply_stash() {
    if [ -z "$stash_sha" ]; then
        return 0
    fi

    if ! git -C "$repo" stash list --format='%H' | grep -qx "$stash_sha"; then
        stash_sha=

        return 0
    fi

    log "reapplying stash $stash_sha"
    if git -C "$repo" stash pop >>"$log_file" 2>&1; then
        stash_sha=

        return 0
    fi

    warn "could not reapply stash $stash_sha; it is still in git stash"

    return 1
}

on_signal() {
    warn "interrupted; see $log_file"

    if [ -d "$repo/.git/rebase-merge" ] || [ -d "$repo/.git/rebase-apply" ]; then
        warn "rebase in progress; stash left for manual recovery"
    else
        reapply_stash || true
    fi

    exit 130
}
trap on_signal INT TERM HUP

log "upgrade start: $repo on $branch"

if [ -n "$(git -C "$repo" stash list)" ]; then
    error "a stash already exists; resolve it before upgrading"

    exit 1
fi

# 1. Fetch first: this is safe with local changes and tells us whether there is anything to do at
#    all.

if ! git -C "$repo" fetch --prune origin >>"$log_file" 2>&1; then
    error "fetch failed; see $log_file"

    exit 1
fi

log "fetched origin"

if ! git -C "$repo" rev-parse --verify --quiet "origin/$branch" >/dev/null; then
    warn "origin/$branch does not exist; skipping repository update"
else
    if git -C "$repo" merge-base --is-ancestor "origin/$branch" HEAD; then
        log "already up to date with origin/$branch"
    else
        # 2. The branch is behind or has diverged. Keep local tracked changes out of the way before
        #    rebasing.

        if [ -n "$(git -C "$repo" status --porcelain --untracked-files=no)" ]; then
            log "stashing local tracked changes"

            git -C "$repo" stash push \
                --message "dots-upgrade $(date -u +%Y%m%dT%H%M%SZ)" >>"$log_file" 2>&1
            stash_sha="$(git -C "$repo" rev-parse --verify refs/stash)"

            log "stashed as $stash_sha"
        else
            log "no tracked changes to stash"
        fi

        if [ -n "$(git -C "$repo" status --porcelain --untracked-files=normal \
            | grep '^??' || true)" ]; then
            log "leaving untracked files in place"
        fi

        # 3. Move the branch onto the remote without merging.

        log "rebasing onto origin/$branch"

        if ! git -C "$repo" rebase "origin/$branch" >>"$log_file" 2>&1; then
            error "rebase failed; restoring local changes (see $log_file)"
            git -C "$repo" rebase --abort >>"$log_file" 2>&1 || true
            reapply_stash || true
            exit 1
        fi

        log "rebase complete"

        # 4. Put the local changes back.

        if ! reapply_stash; then
            error "upgrade finished, but local changes are still stashed"
            exit 1
        fi

        log "upgrade done"
    fi

    mark_upgraded
fi

# Install any missing tools listed for this platform. Configured bespoke repositories are handled
# below too.

if [ -z "${DOTFILES_SOFTWARE_INSTALLED:-}" ]; then
    software_install_repo "$repo"
fi

# Clone, update, and run configured bespoke repositories after this repository.

handle_bespoke_upgrade() {
    local url="$1" dir="$2"

    log "bespoke repository $url at $dir"

    if ! dotconfig_ensure_repo "$url" "$dir" >>"$log_file" 2>&1; then
        warn "could not prepare bespoke repository $url (see $log_file)"
        return 0
    fi

    software_install_repo "$dir"

    if dotconfig_is_local_source "$url"; then
        if [ -w "$dir/.git" ]; then
            if ! env GIT_TERMINAL_PROMPT=0 \
                GIT_SSH_COMMAND="ssh -o BatchMode=yes -o ConnectTimeout=5" \
                timeout 60 git -C "$dir" fetch --prune origin >>"$log_file" 2>&1 ||
                ! env GIT_TERMINAL_PROMPT=0 \
                GIT_SSH_COMMAND="ssh -o BatchMode=yes -o ConnectTimeout=5" \
                timeout 60 git -C "$dir" pull --ff-only >>"$log_file" 2>&1; then
                log "could not update local bespoke directory $url"
            fi
        fi
        log "local bespoke directory $url is managed externally"
        return 0
    fi

    if [ -x "$dir/meta/scripts/upgrade.sh" ]; then
        if ! DOTFILES_SOFTWARE_INSTALLED=1 \
            DOTFILES_UPGRADE_LOG="$log_dir/upgrade.$(dotconfig_repo_slug "$url").log" \
            "$dir/meta/scripts/upgrade.sh"
        then
            warn "upgrade failed for bespoke repository $url"
        fi
    else
        warn "$(show "$dir") has no executable meta/scripts/upgrade.sh"
    fi
}

for_each_bespoke_repo "$repo" handle_bespoke_upgrade
