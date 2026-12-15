#!/usr/bin/env bash

#
# Configuration and bespoke repository helpers.
#
# If you want to actually configure the dotfiles scripts, please see `managed.sh`.
#

bespoke_urls=()

# Trim leading and trailing whitespace from a value.
_dotconfig_trim() {
    local value="$1"

    value="${value#"${value%%[![:space:]]*}"}"
    value="${value%"${value##*[![:space:]]}"}"
    printf '%s' "$value"
}

_dotconfig_unquote() {
    local value="$1"

    case "$value" in
        \"*\") value="${value#\"}" ; value="${value%\"}" ;;
        \'*\') value="${value#\'}" ; value="${value%\'}" ;;
    esac

    printf '%s' "$value"
}

# Read a simple YAML list of repository URLs, optionally under a `repos:` key.
parse_dotconfig_file() {
    local config="$1"
    local line trimmed value

    bespoke_urls=()

    [ -f "$config" ] || return 0

    while IFS= read -r line || [ -n "$line" ]; do
        line="${line%$'\r'}"
        trimmed="$(_dotconfig_trim "$line")"
        [ -n "$trimmed" ] || continue

        case "$trimmed" in
            \#*) continue ;;
        esac

        case "$trimmed" in
            *[[:space:]]\#*)
                trimmed="${trimmed%%[[:space:]]#*}"
                trimmed="$(_dotconfig_trim "$trimmed")"
                [ -n "$trimmed" ] || continue
                ;;
        esac

        case "$trimmed" in
            -*)
                value="${trimmed#-}"
                value="$(_dotconfig_trim "$value")"
                [ -n "$value" ] || continue
                bespoke_urls+=("$(_dotconfig_unquote "$value")")
                ;;
        esac
    done <"$config"
}

# Derive <owner>-<repo> from a repository URL.
dotconfig_repo_slug() {
    local url="$1" clean name rest owner=

    clean="${url%/}"
    clean="${clean%.git}"
    name="${clean##*/}"
    rest="${clean%/*}"

    if [ "$rest" != "$clean" ]; then
        owner="${rest##*[/:]}"
    fi

    if [ -n "$owner" ] && [ "$owner" != "$name" ]; then
        printf '%s-%s\n' "$owner" "$name"
    else
        printf '%s\n' "$name"
    fi
}

# Resolve the on-disk location for a configured repository.
dotconfig_repo_dir() {
    local base="$1" url="$2"

    printf '%s/meta/bespoke/%s\n' "$base" "$(dotconfig_repo_slug "$url")"
}

# Clone a configured repository if it is not already on disk.
dotconfig_ensure_repo() {
    local url="$1" dir="$2"

    if [ -d "$dir/.git" ]; then
        return 0
    fi

    if [ -e "$dir" ] || [ -L "$dir" ]; then
        printf 'error: %s exists but is not a git checkout\n' "$dir" >&2
        return 1
    fi

    mkdir -p "$(dirname "$dir")"
    git clone "$url" "$dir"
}

# Call CALLBACK URL DIR for every configured bespoke repository under BASE_REPO.
for_each_bespoke_repo() {
    local base="$1" callback="$2" i url dir

    shift 2
    parse_dotconfig_file "$base/.dotconfig.yaml"

    for i in "${!bespoke_urls[@]}"; do
        url="${bespoke_urls[$i]}"
        dir="$(dotconfig_repo_dir "$base" "$url")"
        "$callback" "$url" "$dir" "$@"
    done
}

bespoke_dirs=()

_dotconfig_collect_dir() {
    bespoke_dirs+=("$2")
}

# Populate bespoke_dirs with the configured repository checkouts.
collect_bespoke_dirs() {
    bespoke_dirs=()
    for_each_bespoke_repo "$repo" _dotconfig_collect_dir
}

# Print the last configured bespoke repository that provides REL, if any.
bespoke_override_owner() {
    local rel="$1" dir owner=

    for dir in "${bespoke_dirs[@]}"; do
        if [ -d "$dir/.git" ] && [ -e "$dir/$rel" ]; then
            owner="$dir"
        fi
    done

    printf '%s\n' "$owner"
}

override_owned_by_bespoke() {
    [ -n "$(bespoke_override_owner "$1")" ]
}
