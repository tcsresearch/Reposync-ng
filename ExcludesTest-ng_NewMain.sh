#!/usr/bin/env bash

EXCLUDE_FILE="$HOME/bin/excludes/excludes.list"
EXCLUDE_ARGS=()

# --- 1. Parse file (ignoring comments, blank lines, and tabs/spaces) ---
if [[ ! -r "$EXCLUDE_FILE" ]]; then
    echo "Error: Exclude file '$EXCLUDE_FILE' does not exist or is not readable." >&2
    exit 1
fi

while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%%#*}"                                # Strip comments
    line="${line#"${line%%[![:space:]]*}"}"           # Trim leading tabs/spaces
    line="${line%"${line##*[![:space:]]}"}"           # Trim trailing tabs/spaces
    [[ -z "$line" ]] && continue                      # Skip empty lines

    IFS=',' read -ra items <<< "$line"
    for item in "${items[@]}"; do
        item="${item#"${item%%[![:space:]]*}"}"
        item="${item%"${item##*[![:space:]]}"}"
        [[ -n "$item" ]] && EXCLUDE_ARGS+=("--exclude=$item")
    done
done < "$EXCLUDE_FILE"

# --- 2. Preview & Validate ---
if [[ ${#EXCLUDE_ARGS[@]} -eq 0 ]]; then
    echo "Warning: No active exclusions found in '$EXCLUDE_FILE'."
else
    echo "Parsed ${#EXCLUDE_ARGS[@]} exclusion flag(s):"
    printf '  [%s]\n' "${EXCLUDE_ARGS[@]}"
fi

CMD=(dnf5 reposync "${EXCLUDE_ARGS[@]}" --repoid=fedora)

echo -e "\nCommand to execute:"
printf ' %q' "${CMD[@]}"
echo -e "\n"

# --- 3. Interactive Confirmation ---
read -rp "Proceed? [y/N] " confirm
case "$confirm" in
    [yY]|[yY][eE][sS])
        echo "Starting reposync..."
        "${CMD[@]}"
        ;;
    *)
        echo "Aborted."
        exit 0
        ;;
esac
