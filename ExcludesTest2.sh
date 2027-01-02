#!/bin/env bash

# shellcheck source=/dev/null
# shellcheck disable=SC2034

EXCLUDES_DIR="$HOME/bin/excludes"
EXCLUDES_FILE="excludes.list"

REPO_ID="fedora"
DOWNLOAD_DIR="<download_path>"

# Read the file and format it into a space-separated list of --exclude flags
# EXCLUDE_ARGS=$(awk '{for(i=1;i<=NF;i++) printf "--exclude=%s ", $i}' FS=',' $EXCLUDES_DIR/$EXCLUDES_FILE)

EXCLUDE_ARGS=$(awk '
    # Skip full-line comments and blank lines
    /^[[:space:]]*(#|$)/ { next }
    {
        # Strip inline comments and trailing whitespace before splitting fields
        sub(/[[:space:]]*#.*/, "")
        for (i = 1; i <= NF; i++) {
            if ($i != "") {
                printf "--exclude=%s ", $i
            }
        }
    }
' FS=',' "$EXCLUDES_DIR/$EXCLUDES_FILE")


# Execute the reposync command with the generated excludes
# dnf reposync --repoid=$REPO_ID -p $DOWNLOAD_DIR $EXCLUDE_ARGS
# dnf reposync --repoid=$REPO_ID "$EXCLUDE_ARGS"

echo "----- Excludes -----"
echo "$EXCLUDE_ARGS"
echo " "

