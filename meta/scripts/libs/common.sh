#!/usr/bin/env bash

script_dir="${script_dir:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)}"
repo="$(cd "$script_dir/../.." && pwd -P)"
home="$HOME"

now() { date -u +%Y-%m-%dT%H:%M:%SZ; }

log() {
    [ -n "${log_file:-}" ] || return 0
    printf '%s %s\n' "$(now)" "$*" >>"$log_file"
}

warn() {
    if [ -n "${log_file:-}" ]; then
        printf '%s warning: %s\n' "$(now)" "$*" >>"$log_file"
    fi
    printf 'warning: %s\n' "$*" >&2
}

error() {
    if [ -n "${log_file:-}" ]; then
        printf '%s error: %s\n' "$(now)" "$*" >>"$log_file"
    fi
    printf 'error: %s\n' "$*" >&2
}

die() {
    error "$@"
    exit 1
}

# Print PATH with $HOME abbreviated as ~.
show() {
    local path="$1"

    case "$path" in
        "$home")   printf '~\n' ;;
        "$home"/*) printf '~/%s\n' "${path#"$home"/}" ;;
        *)         printf '%s\n' "$path" ;;
    esac
}

# Print a warning header followed by sorted, optionally de-duplicated items.
report_items() {
    local header="$1" unique="$2" line

    shift 2

    printf '%s:\n' "$header" >&2

    if [ "$unique" -eq 1 ]; then
        while IFS= read -r line; do
            printf '  %s\n' "$line" >&2
        done < <(printf '%s\n' "$@" | sort -u)
    else
        while IFS= read -r line; do
            printf '  %s\n' "$line" >&2
        done < <(printf '%s\n' "$@" | sort)
    fi
}
