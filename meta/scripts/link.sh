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

while IFS= read -r -d '' src; do
    rel="${src#"$repo"/}"

    if is_merge_path "$rel"; then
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

if [ -d "$repo/.config/git/hooks" ]; then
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
    local url="$1" dir="$2" rel

    if ! dotconfig_ensure_repo "$url" "$dir"; then
        warn "skipping bespoke repository $url"
        return 0
    fi

    if [ -x "$dir/meta/scripts/link.sh" ]; then
        # A bespoke repository's override paths replace the base copies.
        for rel in "${override_paths[@]}"; do
            if [ -f "$dir/$rel" ] && [ -L "$home/$rel" ]; then
                rm -f -- "$home/$rel"
            fi
        done

        "$dir/meta/scripts/link.sh"

        for rel in "${override_paths[@]}"; do
            if [ -f "$dir/$rel" ] && ! [ "$home/$rel" -ef "$dir/$rel" ]; then
                link_file "$dir/$rel" "$home/$rel"
            fi
        done
    else
        warn "$(show "$dir") has no executable meta/scripts/link.sh"
    fi
}

for_each_bespoke_repo "$repo" handle_bespoke_link

# Software lists are merged across the base and bespoke repositories rather than linked.

collect_merge_repos
merge_software_files
