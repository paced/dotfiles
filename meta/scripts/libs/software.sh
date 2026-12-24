#!/usr/bin/env bash

# Helpers for installing and checking tools in .config/shell/software/<platform>/*-install.txt.

# Make the usual dotfiles-managed tool locations visible even when this runs outside an interactive
# shell that has already sourced env.sh.
software_paths() {
    local p

    export GOPATH="${GOPATH:-$HOME/.go}"

    for p in \
        "${GOPATH}/bin" \
        "$HOME/.proto/shims" \
        "$HOME/.proto/bin" \
        "$HOME/.local/share/pnpm/bin" \
        "$HOME/.local/bin" \
        "$HOME/.bin"
    do
        case ":$PATH:" in
            *":$p:"*) ;;
            *) PATH="$p:$PATH" ;;
        esac
    done

    export PATH
}

software_run() {
    if [ -n "${log_file:-}" ]; then
        "$@" >>"$log_file" 2>&1
    else
        "$@"
    fi
}

software_platforms() {
    local os ids=

    os="$(uname -s)"
    case "$os" in
        Darwin)
            printf '%s\n' macOS
            ;;
        Linux)
            if [ -r /etc/os-release ]; then
                ids="$(. /etc/os-release 2>/dev/null; printf '%s %s' "${ID:-}" "${ID_LIKE:-}")"
            fi

            case " $ids " in
                *debian*|*ubuntu*) printf '%s\n' debian ;;
                *fedora*|*rhel*)   printf '%s\n' fedora ;;
                *arch*)            printf '%s\n' arch ;;
                *)
                    if command -v apt-get >/dev/null 2>&1; then
                        printf '%s\n' debian
                    fi
                    ;;
            esac
            ;;
    esac
}

software_file_manager() {
    local base="${1##*/}"

    case "$base" in
        *-install.txt) printf '%s\n' "${base%-install.txt}" ;;
        *)             printf '%s\n' "" ;;
    esac
}

software_files() {
    local repo="$1" dir plat f base
    local dirs=("$repo/.config/shell/software/common")

    plat="$(software_platforms | head -n 1)"
    if [ -n "$plat" ]; then
        dirs+=("$repo/.config/shell/software/$plat")
    fi

    for dir in "${dirs[@]}"; do
        [ -d "$dir" ] || continue

        for f in "$dir"/*-install.txt; do
            [ -f "$f" ] || continue
            base="${f##*/}"

            # proto-install.txt says to use .proto/.prototools instead.

            case "$base" in
                proto-install.txt) continue ;;
            esac

            printf '%s\n' "$f"
        done
    done
}

software_entries() {
    local file="$1" line

    while IFS= read -r line || [ -n "$line" ]; do
        line="${line%$'\r'}"
        line="${line%%#*}"
        line="${line#"${line%%[![:space:]]*}"}"
        line="${line%"${line##*[![:space:]]}"}"
        [ -n "$line" ] || continue
        printf '%s\n' "$line"
    done <"$file"
}

# Map a package or module entry to the command/tool name it provides.
software_entry_tool() {
    local manager="$1" entry="$2" path

    case "$manager" in
        go)
            path="${entry%@*}"
            case "$path" in
                */v[0-9]|*/v[0-9][0-9]) path="${path%/*}" ;;
            esac
            printf '%s\n' "${path##*/}"
            ;;
        pnpm)
            case "$entry" in
                @biomejs/biome)              printf 'biome\n' ;;
                @typescript/native-preview)  printf 'tsgo\n' ;;
                @playwright/cli)             printf 'playwright-cli\n' ;;
                *)
                    path="${entry%@*}"
                    printf '%s\n' "${path##*/}"
                    ;;
            esac
            ;;
        uv-tool)
            path="${entry%@*}"
            printf '%s\n' "${path##*/}"
            ;;
        *)
            printf '%s\n' "$entry"
            ;;
    esac
}

brew_cache_loaded=0
brew_formulae=()
brew_casks=()

# Load installed brew formulae and casks once per process; launching brew per entry is slow.
software_brew_load() {
    local name

    [ "$brew_cache_loaded" -eq 1 ] && return 0

    brew_cache_loaded=1
    brew_formulae=()
    brew_casks=()

    if ! command -v brew >/dev/null 2>&1; then
        return 0
    fi

    while IFS= read -r name; do
        [ -n "$name" ] && brew_formulae+=("$name")
    done < <(brew list --formula 2>/dev/null || true)

    while IFS= read -r name; do
        [ -n "$name" ] && brew_casks+=("$name")
    done < <(brew list --cask 2>/dev/null || true)
}

software_brew_installed() {
    local entry="$1" item

    software_brew_load

    if [ "${#brew_formulae[@]}" -gt 0 ]; then
        for item in "${brew_formulae[@]}"; do
            [ "$item" = "$entry" ] && return 0
        done
    fi

    if [ "${#brew_casks[@]}" -gt 0 ]; then
        for item in "${brew_casks[@]}"; do
            [ "$item" = "$entry" ] && return 0
        done
    fi

    return 1
}

software_installed() {
    local manager="$1" entry="$2" tool

    tool="$(software_entry_tool "$manager" "$entry")"

    case "$manager" in
        apt)
            if command -v dpkg-query >/dev/null 2>&1; then
                dpkg-query -W -f='${Status}\n' "$entry" 2>/dev/null \
                    | grep -q '^install ok installed$'
            else
                command -v "$tool" >/dev/null 2>&1
            fi
            ;;
        brew)
            if ! command -v brew >/dev/null 2>&1; then
                return 1
            fi

            software_brew_installed "$entry"
            ;;
        go|pnpm|uv-tool)
            command -v "$tool" >/dev/null 2>&1
            ;;
        *)
            command -v "$tool" >/dev/null 2>&1
            ;;
    esac
}

software_apt_update() {
    if [ "$(id -u)" -eq 0 ]; then
        software_run env DEBIAN_FRONTEND=noninteractive apt-get update
    elif command -v sudo >/dev/null 2>&1; then
        software_run sudo env DEBIAN_FRONTEND=noninteractive apt-get update
    else
        warn "cannot update apt: needs root or sudo"
        return 1
    fi
}

software_install_entry() {
    local manager="$1" entry="$2" target

    case "$manager" in
        apt)
            if [ "$(id -u)" -eq 0 ]; then
                software_run env DEBIAN_FRONTEND=noninteractive \
                    apt-get install -y "$entry"
            elif command -v sudo >/dev/null 2>&1; then
                software_run sudo env DEBIAN_FRONTEND=noninteractive \
                    apt-get install -y "$entry"
            else
                warn "cannot install $entry: apt-get needs root or sudo"
                return 1
            fi
            ;;
        brew)
            if ! command -v brew >/dev/null 2>&1; then
                warn "cannot install $entry: brew is not installed"
                return 1
            fi

            brew_cache_loaded=0

            if brew info --formula "$entry" >/dev/null 2>&1; then
                software_run brew install "$entry"
            else
                software_run brew install --cask "$entry"
            fi
            ;;
        go)
            if ! command -v go >/dev/null 2>&1; then
                warn "cannot install $entry: go is not installed"
                return 1
            fi

            target="$entry"
            case "$target" in
                *@*) ;;
                *)   target="${target}@latest" ;;
            esac
            software_run go install "$target"
            ;;
        pnpm)
            if ! command -v pnpm >/dev/null 2>&1; then
                warn "cannot install $entry: pnpm is not installed"
                return 1
            fi

            software_run pnpm add -g "$entry"
            ;;
        uv-tool)
            if ! command -v uv >/dev/null 2>&1; then
                warn "cannot install $entry: uv is not installed"
                return 1
            fi

            software_run uv tool install "$entry"
            ;;
        *)
            warn "unknown installer '$manager' for $entry"
            return 1
            ;;
    esac
}

software_check_repo() {
    local repo="$1" file manager entry tool

    software_paths

    while IFS= read -r file; do
        [ -n "$file" ] || continue
        manager="$(software_file_manager "$file")"

        while IFS= read -r entry; do
            [ -n "$entry" ] || continue
            tool="$(software_entry_tool "$manager" "$entry")"

            if ! software_installed "$manager" "$entry"; then
                printf 'warning: %s is not installed (needed by %s)\n' \
                    "$tool" "${file#"$repo"/}" >&2
            fi
        done < <(software_entries "$file")
    done < <(software_files "$repo")
}

software_install_repo() {
    local repo="$1" file manager entry tool apt_updated=0

    software_paths

    while IFS= read -r file; do
        [ -n "$file" ] || continue
        manager="$(software_file_manager "$file")"
        [ "$manager" = proto ] && continue

        while IFS= read -r entry; do
            [ -n "$entry" ] || continue

            if software_installed "$manager" "$entry"; then
                continue
            fi

            tool="$(software_entry_tool "$manager" "$entry")"
            log "installing missing tool $tool ($entry) from ${file#"$repo"/}"

            if [ "$manager" = apt ] && [ "$apt_updated" -eq 0 ]; then
                if ! software_apt_update; then
                    warn "apt-get update failed; skipping apt installs from ${file#"$repo"/}"
                    break
                fi
                apt_updated=1
            fi

            if ! software_install_entry "$manager" "$entry"; then
                warn "failed to install $entry ($manager) from ${file#"$repo"/}"
            fi
        done < <(software_entries "$file")
    done < <(software_files "$repo")
}
