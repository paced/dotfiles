#!/usr/bin/env bash

# Software lists are merged from every repository instead of linked.

is_merge_path() {
    case "$1" in
        .config/shell/software/*) return 0 ;;
        *) return 1 ;;
    esac
}

merge_repos=()

collect_merge_repo() {
    local url="$1" dir="$2"

    if dotconfig_repo_ready "$url" "$dir"; then
        merge_repos+=("$dir")
    fi
}

collect_merge_repos() {
    merge_repos=("$repo")
    for_each_bespoke_repo "$repo" collect_merge_repo
}

merge_software_rels() {
    local repo_dir

    for repo_dir in "${merge_repos[@]}"; do
        [ -d "$repo_dir/.config/shell/software" ] || continue
        (cd "$repo_dir" && find .config/shell/software -type f -print)
    done | sort -u
}

merge_software_sources() {
    local rel="$1" repo_dir src

    for repo_dir in "${merge_repos[@]}"; do
        src="$repo_dir/$rel"
        [ -f "$src" ] && printf '%s\n' "$src"
    done
}

merge_software_files() {
    local rel src dst parent backup tmp
    local sources=()

    while IFS= read -r rel; do
        [ -n "$rel" ] || continue

        sources=()
        while IFS= read -r src; do
            [ -n "$src" ] && sources+=("$src")
        done < <(merge_software_sources "$rel")

        [ "${#sources[@]}" -gt 0 ] || continue

        dst="$home/$rel"
        parent="$(dirname "$dst")"
        mkdir -p "$parent"
        tmp="$(mktemp "$parent/.merge.XXXXXX")"
        awk 'NF && !seen[$0]++' "${sources[@]}" >"$tmp"
        chmod 644 "$tmp"

        if [ -f "$dst" ] && [ ! -L "$dst" ] && cmp -s "$tmp" "$dst"; then
            rm -f "$tmp"
            continue
        fi

        if [ -L "$dst" ]; then
            rm -f -- "$dst"
        elif [ -e "$dst" ]; then
            if [ -d "$dst" ]; then
                rm -f "$tmp"
                die "$(show "$dst") is a directory; refusing to replace it"
            fi
            backup="$(backup_path "$dst")"
            mv "$dst" "$backup"
        fi

        mv "$tmp" "$dst"
        printf 'merge %s\n' "$(show "$dst")"
    done < <(merge_software_rels)
}
