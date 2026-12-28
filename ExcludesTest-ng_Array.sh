#!/bin/env bash

EXCLUDE_ARGS=()

while IFS= read -r line || [[ -n "$line" ]]; do
    # 1. Strip inline comments (everything from # to end of line)
    line="${line%%#*}"
    
    # 2. Trim leading spaces and tabs
    line="${line#"${line%%[![:space:]]*}"}"
    
    # 3. Trim trailing spaces and tabs
    line="${line%"${line##*[![:space:]]}"}"
    
    # 4. Skip if the remaining line is empty
    [[ -z "$line" ]] && continue
    
    # 5. Split by commas (if multiple packages are on one line) and trim each item
    IFS=',' read -ra items <<< "$line"
    for item in "${items[@]}"; do
        item="${item#"${item%%[![:space:]]*}"}"
        item="${item%"${item##*[![:space:]]}"}"
        [[ -n "$item" ]] && EXCLUDE_ARGS+=("--exclude=$item")
    done
done < "$EXCLUDE_FILE"

# Pass the array safely to dnf5 reposync
dnf5 reposync "${EXCLUDE_ARGS[@]}" --repoid=fedora

