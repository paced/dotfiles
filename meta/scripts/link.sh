#!/usr/bin/env bash

#
# Link this repository into $HOME.
#
# Every managed file (see the excludes in libs/managed.sh) is symlinked to the same relative path
# under ~/. Existing entries are moved aside to <name>.bak.<ext> (or <name>.bak when the name has no
# extension), except existing override symlinks (see override_paths in libs/managed.sh), which are
# replaced so a bespoke downstream repository can override them.
#
# Prezto is linked in two hops so that ~/.zprezto stays a real Prezto checkout that can still be
# updated.
#
# Re-running the script is a no-op for links that are already in place. Pass --verbose (or -v) to
# also report those.
#

set -euo pipefail

# Follow symlinks, so this also works when invoked as ~/.bin/dots-link.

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
. "$script_dir/libs/linking.sh"
. "$script_dir/libs/merge.sh"

verbose=0
for arg in "$@"; do
    case "$arg" in
        -v|--verbose) verbose=1 ;;
        *) die "unknown argument: $arg" ;;
    esac
done

# note: excluded paths live in libs/managed.sh (excludes)

prepare_bespoke_repo() {
    local url="$1" dir="$2"

    if ! dotconfig_ensure_repo "$url" "$dir"; then
        warn "skipping bespoke repository $url"
    fi
}

for_each_bespoke_repo "$repo" prepare_bespoke_repo
collect_bespoke_dirs

while IFS= read -r -d '' src; do
    rel="${src#"$repo"/}"

    if is_merge_path "$rel"; then
        continue
    fi

    if is_override_path "$home/$rel" && override_owned_by_bespoke "$rel"; then
        continue
    fi

    link_file "$src" "$home/$rel"
done < <(find_managed "$repo")

mkdir -p "$home/.bin"
for name in "${bin_commands[@]}"; do
    src="$repo/meta/scripts/$name.sh"
    [ -f "$src" ] || continue
    link_file "$src" "$home/.bin/dots-$name"
done

if [ -d "$repo/.config/git/hooks" ] && ! override_owned_by_bespoke .config/git/hooks; then
    link_dir "$repo/.config/git/hooks" "$home/.config/git/hooks"
fi

# prezto config is special

repo_runcoms="$repo/.zprezto/runcoms"
prezto_runcoms="$home/.zprezto/runcoms"

if [ -d "$repo_runcoms" ]; then
    if [ ! -d "$home/.zprezto" ]; then
        warn "$(show "$home/.zprezto") does not exist;" \
            "skipping Prezto runcoms (install Prezto first)"
    else
        mkdir -p "$prezto_runcoms"
        for src in "$repo_runcoms"/*; do
            [ -f "$src" ] || continue
            name="${src##*/}"
            link_file "$src" "$prezto_runcoms/$name"
            link_file "$prezto_runcoms/$name" "$home/.$name"
        done
    fi
fi

# Run configured bespoke repositories' link scripts.
handle_bespoke_link() {
    local url="$1" dir="$2" rel owner status=0

    if ! dotconfig_repo_ready "$url" "$dir"; then
        return 0
    fi

    if [ ! -x "$dir/meta/scripts/link.sh" ]; then
        if ! dotconfig_is_local_source "$url"; then
            warn "$(show "$dir") has no executable meta/scripts/link.sh"
        fi
        return 0
    fi

    # Override paths are owned by the last configured bespoke repository that provides them.

    for rel in "${override_paths[@]}"; do
        [ -e "$dir/$rel" ] || continue
        owner="$(bespoke_override_owner "$rel")"

        if [ "$owner" = "$dir" ]; then
            # Let this repository's script replace a stale link without backing it up.

            if [ -L "$home/$rel" ] && ! [ "$home/$rel" -ef "$dir/$rel" ]; then
                rm -f -- "$home/$rel"
            fi
        elif [ -L "$home/$rel" ] || [ ! -e "$home/$rel" ]; then
            # A later bespoke repository owns this path. Present this repository's copy to its
            # script so the path is treated as already linked, then restore the owner's link.

            rm -f -- "$home/$rel"
            mkdir -p "$(dirname "$home/$rel")"
            ln -s "$dir/$rel" "$home/$rel"
        fi
    done

    if "$dir/meta/scripts/link.sh"; then
        status=0
    else
        status=$?
    fi

    # Restore paths owned by a later repository and make sure this repository's final overrides
    # are in place.

    for rel in "${override_paths[@]}"; do
        [ -e "$dir/$rel" ] || continue
        owner="$(bespoke_override_owner "$rel")"

        if [ "$owner" = "$dir" ]; then
            if ! [ "$home/$rel" -ef "$dir/$rel" ]; then
                if [ -d "$dir/$rel" ]; then
                    link_dir "$dir/$rel" "$home/$rel"
                else
                    link_file "$dir/$rel" "$home/$rel"
                fi
            fi
        elif [ -n "$owner" ] && [ -L "$home/$rel" ] && ! [ "$home/$rel" -ef "$owner/$rel" ]; then
            rm -f -- "$home/$rel"
            ln -s "$owner/$rel" "$home/$rel"
        fi
    done

    if [ "$status" -ne 0 ]; then
        return "$status"
    fi
}

for_each_bespoke_repo "$repo" handle_bespoke_link

# Software lists are merged across the base and bespoke repositories rather than linked.

collect_merge_repos
merge_software_files
