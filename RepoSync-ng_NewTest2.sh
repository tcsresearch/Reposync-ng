#!/usr/bin/env bash
set -euo pipefail

# New in v2: Added config option to hide disabled repos in help screen.

# ==============================================================================
# Configuration
# ==============================================================================
BASE_REPO_DIR="${HOME}/dnf5-repos"
EXCLUDE_DIR="${HOME}/bin/excludes"
LOG_DIR="${HOME}/bin/logs"
BFUNC_DIR="${HOME}/bin/functions"

# Set to 'true' to show disabled repos in the usage list, or 'false' for enabled only
SHOW_DISABLED_IN_HELP=false

# ==============================================================================
# Source .bfunc Library
# ==============================================================================
if [[ -d "$BFUNC_DIR" ]]; then
    shopt -s nullglob
    for _bfunc_file in "${BFUNC_DIR}"/*.bfunc; do
        # shellcheck source=/dev/null
        source "$_bfunc_file"
    done
    shopt -u nullglob
    unset _bfunc_file
fi

# Fallback status helper (only defined if not already provided by your .bfunc files)
if ! declare -F Print_Status >/dev/null 2>&1; then
    function Print_Status() {
        local status="$1"
        local label="$2"
        local detail="${3:-}"
        local tag=""

        case "$status" in
            OK)
                tag="${_C_Green:-\e[32m}[ OK ]${_C_Reset:-\e[0m}"
                ;;
            WARN)
                tag="${_C_Orange:-\e[38;5;208m}[ WARN ]${_C_Reset:-\e[0m}"
                ;;
            ERROR|*)
                tag="${_C_Red:-\e[31m}[ ERROR ]${_C_Reset:-\e[0m}"
                ;;
        esac

        if [[ -n "$detail" ]]; then
            printf '%s: %b %s\n' "$label" "$tag" "$detail"
        else
            printf '%s: %b\n' "$label" "$tag"
        fi
    }
fi

# ==============================================================================
# Usage Helper — Lists system repositories filtered by SHOW_DISABLED_IN_HELP
# ==============================================================================
function _Do_RepoSync_Usage() {
    local -n _repos_ref="$1"
    local repo_id=""
    local status=""
    local status_badge=""
    local shown_count=0
    local -a sorted_ids=()

    printf 'Usage: %s <repo_id>\n\n' "$(basename "$0")" >&2
    printf 'Description:\n' >&2
    printf '  Parses excludes (%s/<repo_id>.excludes), previews the dnf5 reposync\n' "$EXCLUDE_DIR" >&2
    printf '  command, and syncs <repo_id> into %s/<repo_id>.\n\n' "$BASE_REPO_DIR" >&2

    if [[ "$SHOW_DISABLED_IN_HELP" == "true" ]]; then
        printf 'Available system repositories (all):\n' >&2
    else
        printf 'Available system repositories (enabled only):\n' >&2
    fi

    if (( ${#_repos_ref[@]} > 0 )); then
        mapfile -t sorted_ids < <(printf '%s\n' "${!_repos_ref[@]}" | sort)

        for repo_id in "${sorted_ids[@]}"; do
            status="${_repos_ref[$repo_id]}"

            # Skip disabled repos unless SHOW_DISABLED_IN_HELP is set to true
            if [[ "$status" != "enabled" && "$SHOW_DISABLED_IN_HELP" != "true" ]]; then
                continue
            fi

            if [[ "$status" == "enabled" ]]; then
                status_badge="${_C_Green:-\e[32m}(enabled)${_C_Reset:-\e[0m}"
            else
                status_badge="${_C_Orange:-\e[38;5;208m}(disabled)${_C_Reset:-\e[0m}"
            fi

            printf '  - %-35s %b\n' "$repo_id" "$status_badge" >&2
            ((shown_count++)) || true
        done
    fi

    if (( shown_count == 0 )); then
        printf '  (none found)\n' >&2
    fi
}

# ==============================================================================
# Exclude File Parser — Strips comments, blank lines, and tabs/spaces
# ==============================================================================
function Build_Exclude_Args() {
    local exclude_file="$1"
    local -n _out_args="$2"
    local line=""
    local -A seen=()

    _out_args=()

    if [[ ! -f "$exclude_file" ]]; then
        Print_Status "WARN" "Excludes" "No exclude file found at '$exclude_file'; syncing without excludes."
        return 0
    fi

    if [[ ! -r "$exclude_file" ]]; then
        Print_Status "ERROR" "Excludes" "Exclude file is not readable: '$exclude_file'" >&2
        return 1
    fi

    while IFS= read -r line || [[ -n "$line" ]]; do
        # Strip inline comments (#...) and leading/trailing spaces or tabs
        line="${line%%#*}"
        line="${line#"${line%%[![:space:]]*}"}"
        line="${line%"${line##*[![:space:]]}"}"

        # Skip empty lines and deduplicate entries
        [[ -z "$line" ]] && continue
        if [[ -z "${seen[$line]:-}" ]]; then
            seen["$line"]=1
            _out_args+=("--exclude=$line")
        fi
    done < "$exclude_file"

    Print_Status "OK" "Excludes" "Loaded ${#_out_args[@]} unique exclude rule(s) from '$exclude_file'"
}

# ==============================================================================
# Dry-Run Preview & Confirmation Prompt
# ==============================================================================
function Confirm_RepoSync() {
    local target_repo="$1"
    local dest_dir="$2"
    shift 2
    local -a exclude_args=("$@")
    local reply=""

    printf '\n%b=== Dry-Run Preview ===%b\n' "${_C_Cyan:-\e[36m}" "${_C_Reset:-\e[0m}"
    printf '  Repository : %s\n' "$target_repo"
    printf '  Destination: %s\n' "$dest_dir"
    printf '  Excludes   : %d flag(s)\n' "${#exclude_args[@]}"

    if (( ${#exclude_args[@]} > 0 )); then
        printf '               %s\n' "${exclude_args[*]}"
    fi

    printf '\nCommand to execute:\n'
    printf '  dnf5 reposync --repo=%q --destdir=%q' "$target_repo" "$dest_dir"
    if (( ${#exclude_args[@]} > 0 )); then
        printf ' %q' "${exclude_args[@]}"
    fi
    printf ' --download-metadata --delete\n\n'

    if [[ ! -t 0 ]]; then
        Print_Status "ERROR" "Confirmation" "Non-interactive shell detected; aborting confirmation prompt." >&2
        return 1
    fi

    read -r -p "Proceed with sync? [y/N]: " reply
    if [[ ! "$reply" =~ ^[Yy]([Ee][Ss])?$ ]]; then
        Print_Status "WARN" "Aborted" "Sync cancelled by user."
        return 1
    fi
    return 0
}

# ==============================================================================
# Core Sync Function with Validation & Exit-Code Logging
# ==============================================================================
function Do_RepoSync() {
    local target_repo="$1"
    local dest_dir="$2"
    shift 2
    local -a exclude_args=("$@")
    local exit_code=0
    local log_file="${LOG_DIR}/dnf5-reposync-${target_repo}.log"

    # Guard against dangerous destination paths when using --delete
    case "${dest_dir%/}" in
        ""|"/bin"|"/boot"|"/dev"|"/etc"|"/home"|"/lib"|"/lib64"|"/opt"|"/proc"|"/root"|"/run"|"/sbin"|"/srv"|"/sys"|"/tmp"|"/usr"|"/var"|"${HOME%/}")
            Print_Status "ERROR" "Path Guard" "Refusing to run --delete on protected path: '$dest_dir'" >&2
            return 1
            ;;
    esac

    # Ensure destination and log directories exist and are writable
    mkdir -p "$dest_dir" "$LOG_DIR"

    if [[ ! -w "$dest_dir" ]]; then
        Print_Status "ERROR" "Destination" "Directory is not writable: '$dest_dir'" >&2
        return 1
    fi

    printf '\n%bSyncing %s to %s...%b\n' "${_C_Cyan:-\e[36m}" "$target_repo" "$dest_dir" "${_C_Reset:-\e[0m}"

    if dnf5 reposync \
        --repo="$target_repo" \
        --destdir="$dest_dir" \
        "${exclude_args[@]}" \
        --download-metadata \
        --delete; then
        Print_Status "OK" "dnf5 reposync ($target_repo)"
        return 0
    else
        exit_code=$?
        Print_Status "ERROR" "dnf5 reposync ($target_repo)" "Exited with code $exit_code (see $log_file)" >&2
        printf '[%s] ERROR: dnf5 reposync failed for %s with exit code %d\n' \
            "$(date '+%Y-%m-%d %H:%M:%S')" "$target_repo" "$exit_code" >> "$log_file"
        return "$exit_code"
    fi
}

# ==============================================================================
# Main Entrypoint
# ==============================================================================
function main() {
    local target_repo="${1:-}"
    local -A repo_status=()
    local -a exclude_args=()
    local id="" state="" reply=""

    if ! command -v dnf5 >/dev/null 2>&1; then
        Print_Status "ERROR" "Dependency" "dnf5 command not found." >&2
        exit 127
    fi

    # Load all configured system repos and their enabled/disabled states
    while read -r id state; do
        [[ -n "$id" && "$id" != "repo" ]] && repo_status["$id"]="$state"
    done < <(dnf5 repo list --all --quiet 2>/dev/null | awk 'NR>1 && NF>=3 {print $1, $NF}')

    if [[ "$target_repo" == "-h" || "$target_repo" == "--help" ]]; then
        _Do_RepoSync_Usage repo_status
        exit 0
    fi

    if [[ -z "$target_repo" ]]; then
        Print_Status "ERROR" "Usage" "Missing repository ID." >&2
        _Do_RepoSync_Usage repo_status
        exit 1
    fi

    if [[ ! "$target_repo" =~ ^[a-zA-Z0-9._-]+$ ]] || [[ ! -v repo_status["$target_repo"] ]]; then
        Print_Status "ERROR" "Validation" "Invalid or unknown repository: '$target_repo'" >&2
        _Do_RepoSync_Usage repo_status
        exit 1
    fi

    # Warn and confirm if the selected repo is disabled
    if [[ "${repo_status[$target_repo]}" != "enabled" ]]; then
        Print_Status "WARN" "Repository Status" "'$target_repo' is currently disabled on this system." >&2
        if [[ ! -t 0 ]]; then
            Print_Status "ERROR" "Confirmation" "Non-interactive shell detected; refusing to sync disabled repo." >&2
            exit 1
        fi
        read -r -p "Are you sure you want to sync disabled repo '$target_repo'? [y/N]: " reply
        if [[ ! "$reply" =~ ^[Yy]([Ee][Ss])?$ ]]; then
            Print_Status "WARN" "Aborted" "Sync of disabled repository '$target_repo' cancelled."
            exit 1
        fi
    fi

    local dest_dir="${BASE_REPO_DIR}/${target_repo}"
    local exclude_file="${EXCLUDE_DIR}/${target_repo}.excludes"

    Build_Exclude_Args "$exclude_file" exclude_args
    Confirm_RepoSync "$target_repo" "$dest_dir" "${exclude_args[@]}"
    Do_RepoSync "$target_repo" "$dest_dir" "${exclude_args[@]}"
}

main "$@"
