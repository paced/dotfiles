#!/usr/bin/env bash

# files and directories to never link
excludes=(.gitignore AGENTS.md README.md LICENSE renovate.json .dotconfig.yaml \
    .dotconfig.example.yaml .zprezto meta .bin .config/git/hooks out)

# meta/scripts/<name>.sh commands made available on PATH as ~/.bin/dots-<name>.
bin_commands=(check link)

# Managed paths a bespoke downstream repository may override.
override_paths=(.gitconfig .config/git/ignore .config/git/hooks \
    .config/opencode/opencode.jsonc .config/opencode/AGENTS.md \
    .config/shell/env.Linux.sh)

# Names that are never dotfiles, pruned wherever they appear.
prune_names=(.git node_modules)

# Top-level locations under $HOME that managed links can live in and that can disappear from the
# repo.
#
# check.sh searches these for links whose source was removed, which it otherwise could not find once
# the directory itself is gone. Top-level dotfiles are already covered by scanning $HOME directly.
# Add a new top-level location here if it can be removed as a whole.
roots=(.config .ssh .proto projects Projects)

# Print every managed file in REPO, NUL-separated for `while read -r -d ''`.
is_override_path() {
    local dst="$1" path

    for path in "${override_paths[@]}"; do
        [ "$dst" = "$home/$path" ] && return 0
    done

    return 1
}

find_managed() {
    local repo="$1" e n
    local args=(-path "$repo/${excludes[0]}")

    for e in "${excludes[@]:1}"; do
        args+=(-o -path "$repo/$e")
    done

    for n in "${prune_names[@]}"; do
        args+=(-o -name "$n")
    done

    find "$repo" \( "${args[@]}" \) -prune -o -type f -print0
}
