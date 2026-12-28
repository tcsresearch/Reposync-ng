#!/bin/env bash

mapfile -t EXCLUDE_ARGS < <(
    awk -F',' '
        {
            # Strip comments and leading/trailing spaces/tabs
            sub(/#.*/, "")
            gsub(/^[ \t]+|[ \t]+$/, "")
            if ($0 == "") next
            
            # Loop through comma-separated entries on the line
            for (i = 1; i <= NF; i++) {
                gsub(/^[ \t]+|[ \t]+$/, "", $i)
                if ($i != "") printf "--exclude=%s\n", $i
            }
        }
    ' "$EXCLUDE_FILE"
)

dnf5 reposync "${EXCLUDE_ARGS[@]}" --repoid=fedora

