#!/usr/bin/env bash

# Helpers for moving existing paths aside and linking repository paths into $HOME.

backup_path() {
    local path="$1" candidate base ext name n

    name="${path##*/}"
    ext="${name##*.}"
    base="$path.bak"

    if [ "$ext" != "$name" ] && [ "$name" != ".$ext" ]; then
        base="$path.bak.$ext"
    fi

    candidate="$base"
    n=1
    while [ -e "$candidate" ] || [ -L "$candidate" ]; do
        candidate="$base.$n"
        n=$((n + 1))
    done

    printf '%s\n' "$candidate"
}

link_file() {
    local src="$1" dst="$2" parent backup

    if [ -e "$dst" ] && [ "$dst" -ef "$src" ]; then
        if [ "${verbose:-0}" -eq 1 ]; then
            printf 'noop %s\n' "$(show "$dst")"
        fi
        return 0
    fi

    if [ -d "$dst" ] && [ ! -L "$dst" ]; then
        die "$(show "$dst") is a directory; refusing to replace it"
    fi

    if [ -e "$dst" ] || [ -L "$dst" ]; then
        if [ -L "$dst" ] && is_override_path "$dst"; then
            # A bespoke downstream repository may override this path.
            rm -f -- "$dst"
        else
            backup="$(backup_path "$dst")"
            mv "$dst" "$backup"
        fi
    fi

    parent="$(dirname "$dst")"
    mkdir -p "$parent"
    if [ "$parent" = "$home/.ssh" ]; then
        chmod 700 "$parent"
    fi

    ln -s "$src" "$dst"
    printf 'link %s\n' "$(show "$dst")"
}

# Symlink a whole directory.
link_dir() {
    local src="$1" dst="$2" parent backup

    if [ -e "$dst" ] && [ "$dst" -ef "$src" ]; then
        if [ "${verbose:-0}" -eq 1 ]; then
            printf 'noop %s\n' "$(show "$dst")"
        fi
        return 0
    fi

    if [ -d "$dst" ] && [ ! -L "$dst" ]; then
        warn "$(show "$dst") is a real directory; leaving it alone"
        return 0
    fi

    if [ -e "$dst" ] || [ -L "$dst" ]; then
        if [ -L "$dst" ] && is_override_path "$dst"; then
            # A bespoke downstream repository may override this path.

            rm -f -- "$dst"
        else
            backup="$(backup_path "$dst")"
            mv "$dst" "$backup"
        fi
    fi

    parent="$(dirname "$dst")"
    mkdir -p "$parent"

    ln -s "$src" "$dst"
    printf 'link %s\n' "$(show "$dst")"
}
