#!/usr/bin/env bash

#
# Health-check for dotfiles.
#
# Only backups belonging to paths this repo manages are considered.
#

set -euo pipefail

# Follow symlinks, so this also works when invoked as ~/.bin/dots-check.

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
. "$script_dir/libs/managed.sh"
. "$script_dir/libs/config.sh"
. "$script_dir/libs/software.sh"
. "$script_dir/libs/merge.sh"

leftovers=()

consider() {
    local dst="$1" f

    for f in "$dst".bak "$dst".bak.*; do
        if [ -e "$f" ] || [ -L "$f" ]; then
            leftovers+=("$(show "$f")  (linked target: $(show "$dst"))")
        fi
    done
}

while IFS= read -r -d '' src; do
    rel="${src#"$repo"/}"
    consider "$home/$rel"
done < <(find_managed "$repo")

for name in "${bin_commands[@]}"; do
    src="$repo/meta/scripts/$name.sh"
    [ -f "$src" ] || continue
    consider "$home/.bin/dots-$name"
done

consider "$home/.dotfiles"
consider "$home/.config/git/hooks"

for src in "$repo/.zprezto/runcoms"/*; do
    [ -f "$src" ] || continue
    name="${src##*/}"
    consider "$home/.zprezto/runcoms/$name"
    consider "$home/.$name"
done

if [ "${#leftovers[@]}" -gt 0 ]; then
    report_items \
        "warning: ${#leftovers[@]} backup file(s) still need to be checked then deleted" \
        0 "${leftovers[@]}"
fi


link_problems=()

# Check that the destination resolves back to its file in this repo, not just to the Prezto runcom.
check_link() {
    local src="$1" dst="$2" rel="${3:-}" target

    if [ -z "$rel" ]; then
        rel="${src#"$repo"/}"
    fi

    if [ "$dst" -ef "$src" ]; then
        return 0
    fi

    if [ ! -e "$dst" ] && [ ! -L "$dst" ]; then
        link_problems+=("$(show "$dst") is missing (expected $rel)")
        return 0
    fi

    # Dangling links are reported by the scan below.
    if [ -L "$dst" ] && [ ! -e "$dst" ]; then
        return 0
    fi

    if [ -L "$dst" ]; then
        target="$(readlink "$dst")"
        link_problems+=("$(show "$dst") -> $(show "$target") does not end at $rel")
    else
        link_problems+=("$(show "$dst") is not a symlink (expected $rel)")
    fi
}

# Bespoke repositories may override managed paths, replacing the base repository's links.

collect_bespoke_dirs

for rel in "${override_paths[@]}"; do
    owner="$(bespoke_override_owner "$rel")"

    if [ -n "$owner" ]; then
        check_link "$owner/$rel" "$home/$rel" "$rel"
    elif [ -e "$repo/$rel" ]; then
        check_link "$repo/$rel" "$home/$rel" "$rel"
    fi
done

while IFS= read -r -d '' src; do
    rel="${src#"$repo"/}"

    case " ${override_paths[*]} " in
        *" $rel "*) continue ;;
    esac

    if is_merge_path "$rel"; then
        continue
    fi

    check_link "$src" "$home/$rel"
done < <(find_managed "$repo")

# Verify merged software lists against every repository's contributions.

collect_merge_repos
while IFS= read -r rel; do
    [ -n "$rel" ] || continue

    sources=()
    while IFS= read -r src; do
        [ -n "$src" ] && sources+=("$src")
    done < <(merge_software_sources "$rel")

    [ "${#sources[@]}" -gt 0 ] || continue

    dst="$home/$rel"
    if [ ! -f "$dst" ] || [ -L "$dst" ]; then
        link_problems+=("$(show "$dst") is missing or not a merged software file")
        continue
    fi

    if ! diff -q <(awk 'NF && !seen[$0]++' "${sources[@]}") "$dst" >/dev/null 2>&1; then
        link_problems+=("$(show "$dst") does not match the merged software lists")
    fi
done < <(merge_software_rels)

for name in "${bin_commands[@]}"; do
    src="$repo/meta/scripts/$name.sh"
    [ -f "$src" ] || continue
    check_link "$src" "$home/.bin/dots-$name"
done

# ~/.dotfiles should point at the repository itself.

dotfiles_link="$home/.dotfiles"
if [ "$dotfiles_link" -ef "$repo" ]; then
    :
elif [ -L "$dotfiles_link" ]; then
    shown="$(show "$dotfiles_link") -> $(show "$(readlink "$dotfiles_link")")"
    link_problems+=("$shown does not point at this repository")
elif [ -e "$dotfiles_link" ]; then
    link_problems+=("$(show "$dotfiles_link") exists but is not a symlink to this repository")
else
    link_problems+=("$(show "$dotfiles_link") is missing (expected a symlink to this repository)")
fi

if [ -d "$home/.zprezto" ]; then
    for src in "$repo/.zprezto/runcoms"/*; do
        [ -f "$src" ] || continue
        name="${src##*/}"
        check_link "$src" "$home/.zprezto/runcoms/$name"
        check_link "$src" "$home/.$name"
    done
fi

if [ "${#link_problems[@]}" -gt 0 ]; then
    report_items \
        "warning: ${#link_problems[@]} link(s) do not resolve to this repository" \
        0 "${link_problems[@]}"
fi

# Managed locations must not contain dangling symlinks, including links whose source file was
# removed from the repo.

scan_dirs=(
    "$home"
    "$home/.bin"
    "$home/.zprezto/runcoms"
)
while IFS= read -r -d '' src; do
    rel="${src#"$repo"/}"

    # Parent directory without forking dirname: one process per managed file is measurable on large
    # trees.

    case "$rel" in
        */*) scan_dirs+=("$home/${rel%/*}") ;;
        *)   scan_dirs+=("$home") ;;
    esac
done < <(find_managed "$repo")

dangling=()
while IFS= read -r dir; do
    [ -d "$dir" ] || continue
    while IFS= read -r -d '' link; do
        [ -e "$link" ] || dangling+=("$(show "$link") -> $(show "$(readlink "$link")")")
    done < <(find "$dir" -maxdepth 1 -type l -print0 2>/dev/null)
done < <(printf '%s\n' "${scan_dirs[@]}" | sort -u)

#
# A file deleted from the repo leaves its link behind.
#
# When the whole directory it lived in went away too, that directory is not in scan_dirs, so look
# inside the roots that outlive it. Only links pointing back into this repo are collected here, so
# unrelated broken links elsewhere don't add noise.
#

for root in "${roots[@]}"; do
    [ -d "$home/$root" ] || continue

    while IFS= read -r -d '' link; do
        if [ -e "$link" ]; then
            continue
        fi

        target="$(readlink "$link")"
        case "$target" in
            "$repo"/*) dangling+=("$(show "$link") -> $(show "$target")") ;;
        esac
    done < <(find "$home/$root" -maxdepth 4 \
        \( -name .git -o -name node_modules \) -prune -o -type l -print0 2>/dev/null)
done

if [ "${#dangling[@]}" -gt 0 ]; then
    report_items "warning: ${#dangling[@]} dangling symlink(s)" 1 "${dangling[@]}"
fi

# The local main branch should contain every commit on origin/main.

repo_ok=0
main_sha="$(git -C "$repo" rev-parse --verify --quiet refs/heads/main 2>/dev/null || true)"
remote_sha="$(GIT_TERMINAL_PROMPT=0 git -C "$repo" ls-remote --heads origin main 2>/dev/null \
    | cut -f1)" || true

if [ -z "$main_sha" ]; then
    warn "no main branch in $(show "$repo")"
elif [ -z "$remote_sha" ]; then
    warn "could not read main from origin (network or credentials?)"
elif [ "$remote_sha" = "$main_sha" ]; then
    repo_ok=1
elif ! git -C "$repo" cat-file -e "$remote_sha^{commit}" 2>/dev/null; then
    warn "local dotfiles not up-to-date (${remote_sha:0:12}); fetch, then fast-forward."
else
    ahead="$(git -C "$repo" rev-list --count "$remote_sha..main")"
    behind="$(git -C "$repo" rev-list --count "main..$remote_sha")"

    if [ "$behind" -eq 0 ]; then
        printf 'info: local dotfiles are ahead of origin/main by %s\n' "$ahead"
        repo_ok=1
    elif [ "$ahead" -eq 0 ]; then
        warn "local dotfiles are behind origin/main by $behind; fast-forward it:"
        git -C "$repo" log --oneline -n 10 "main..$remote_sha" | sed 's/^/  /' >&2
    else
        note="local main has diverged from origin/main (ahead $ahead, behind $behind);"
        note+=" pull, then rebase."
        warn "$note"
        git -C "$repo" log --oneline -n 10 "main..$remote_sha" | sed 's/^/  /' >&2
    fi
fi

# Remind the user to commit any uncommitted changes before upgrading.

dirty="$(git -C "$repo" status --porcelain 2>/dev/null || true)"
if [ -n "$dirty" ]; then
    warn "$(printf '%d uncommitted change(s) in %s:' \
        "$(printf '%s\n' "$dirty" | wc -l | tr -d ' ')" "$(show "$repo")")"
    printf '%s\n' "$dirty" | sed 's/^/  /' >&2
fi

# stashes mean a previous upgrade did not finish; the repo should have none.

stashes="$(git -C "$repo" stash list 2>/dev/null || true)"
if [ -n "$stashes" ]; then
    warn "$(printf '%d stash(es) in this repository (an upgrade may have failed):' \
        "$(printf '%s\n' "$stashes" | wc -l | tr -d ' ')")"
    printf '%s\n' "$stashes" | sed 's/^/  /' >&2
fi

# Prezto should remain up-to-date once we know our dotfiles are in order.

prezto="$home/.zprezto"

if [ "$repo_ok" -eq 1 ] && [ -d "$prezto/.git" ]; then
    upstream="$(git -C "$prezto" rev-parse --abbrev-ref --symbolic-full-name '@{u}' \
        2>/dev/null || true)"

    if [ -z "$upstream" ]; then
        warn "prezto has no upstream branch to compare with"
    else
        branch="${upstream#*/}"
        prezto_sha="$(git -C "$prezto" rev-parse HEAD)"
        prezto_remote_sha="$(GIT_TERMINAL_PROMPT=0 git -C "$prezto" ls-remote --heads origin \
            "$branch" 2>/dev/null | cut -f1)" || true

        if [ -z "$prezto_remote_sha" ]; then
            warn "could not read $branch from prezto origin (network or credentials?)"
        elif [ "$prezto_remote_sha" = "$prezto_sha" ]; then
            :
        elif ! git -C "$prezto" cat-file -e "$prezto_remote_sha^{commit}" 2>/dev/null; then
            warn "prezto does not have $upstream (${prezto_remote_sha:0:12}); fetch it."
        else
            prezto_ahead="$(git -C "$prezto" rev-list --count "$prezto_remote_sha..HEAD")"
            prezto_behind="$(git -C "$prezto" rev-list --count "HEAD..$prezto_remote_sha")"

            if [ "$prezto_behind" -eq 0 ]; then
                printf 'prezto is ahead of %s by %s (local commits)!\n' "$upstream" "$prezto_ahead"
            elif [ "$prezto_ahead" -eq 0 ]; then
                warn "prezto is behind $upstream by $prezto_behind; fast-forward it."
            else
                warn "prezto has diverged from $upstream (ahead $prezto_ahead, behind $prezto_behind); rebase."
            fi
        fi
    fi
fi

# Tools listed in .config/shell/software for this platform should be installed.

if [ -z "${DOTFILES_SOFTWARE_CHECKED:-}" ]; then
    software_check_repo "$repo"
fi

# Check configured bespoke repositories.

# A bespoke check script may not know that a later bespoke repository overrides a path. Point the
# overridden paths at this repository's copy while its check runs, then restore the real links.

swapped_rels=()
swapped_targets=()

restore_swapped_links() {
    local i rel target

    for ((i = ${#swapped_rels[@]} - 1; i >= 0; i--)); do
        rel="${swapped_rels[$i]}"
        target="${swapped_targets[$i]}"

        rm -f -- "$home/$rel"
        if [ -n "$target" ]; then
            mkdir -p "$(dirname "$home/$rel")"
            ln -s "$target" "$home/$rel"
        fi
    done

    swapped_rels=()
    swapped_targets=()
}

trap restore_swapped_links EXIT

swap_override_links_for_check() {
    local dir="$1" rel owner target

    for rel in "${override_paths[@]}"; do
        [ -e "$dir/$rel" ] || continue

        owner="$(bespoke_override_owner "$rel")"
        [ "$owner" = "$dir" ] && continue

        if [ "$home/$rel" -ef "$dir/$rel" ]; then
            continue
        fi

        # Only swap symlinks or missing paths; leave real files for the check to report.
        if [ -e "$home/$rel" ] && [ ! -L "$home/$rel" ]; then
            continue
        fi

        if [ -L "$home/$rel" ]; then
            target="$(readlink "$home/$rel")"
        else
            target=
        fi

        swapped_rels+=("$rel")
        swapped_targets+=("$target")

        rm -f -- "$home/$rel"
        mkdir -p "$(dirname "$home/$rel")"
        ln -s "$dir/$rel" "$home/$rel"
    done
}

handle_bespoke_check() {
    local url="$1" dir="$2" status=0

    if ! dotconfig_repo_ready "$url" "$dir"; then
        if dotconfig_is_local_source "$url"; then
            warn "local bespoke directory $url is not linked at $(show "$dir")"
        else
            warn "bespoke repository $url is not cloned at $(show "$dir")"
        fi
        return 0
    fi

    software_check_repo "$dir"

    # Local directory references are managed outside this tree (for example on the host); their own
    # check scripts may assume Git credentials or writable checkouts that are not available here.

    if dotconfig_is_local_source "$url"; then
        return 0
    fi

    if [ -x "$dir/meta/scripts/check.sh" ]; then
        swap_override_links_for_check "$dir"
        if ! DOTFILES_SOFTWARE_CHECKED=1 "$dir/meta/scripts/check.sh"; then
            status=1
        fi
        restore_swapped_links

        if [ "$status" -ne 0 ]; then
            warn "check failed for bespoke repository $(show "$dir")"
        fi
    else
        warn "$(show "$dir") has no executable meta/scripts/check.sh"
    fi
}

for_each_bespoke_repo "$repo" handle_bespoke_check

# Duplicate entries in the inherited $PATH are worth knowing about too.

dupes=()
if [ -n "${PATH:-}" ]; then
    while IFS= read -r entry; do
        dupes+=("$entry")
    done < <(printf '%s\n' "$PATH" | tr ':' '\n' | grep -v '^$' | sort | uniq -d)
fi

if [ "${#dupes[@]}" -gt 0 ]; then
    report_items "warning: \$PATH entries seen more than once" 0 "${dupes[@]}"
fi

exit 0
