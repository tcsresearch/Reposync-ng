#!/bin/env bash

# shellcheck disable=SC2034
# shellcheck source=/dev/null

# Configuration #
CONFIG_FILE="$HOME/bin/config/RepoSyncTest.conf"
FUNCTIONS_FILE="$HOME/bin/functions/RepoSyncTest5.bfunc"
EXCLUDES_FILE="$HOME/bin/excludes/excludes.list"
COLORS_FILE="$HOME/bin/config/Colors2.conf"

IS_ColorsFile_Loaded="0"

############################################################################


# TODO: Make a single function that sanity checks and sources an individual file specified as an arg.
#	e.g. 'source_if_exist FILE'

function SanityChecker_ColorsFileExists() {
# Ensure the colors file exists
	if [ -f "$COLORS_FILE" ]; then
    	source "$COLORS_FILE"
		Is_ColorsFile_Loaded="1"
	else
    	echo "ERROR: Excludes file $COLORS_FILE not found." >&2
    	return 1
fi
}

function SanityChecker_FunctionsFileExists() {
# Ensure the functions file exists
	if [ -f "$FUNCTIONS_FILE" ]; then
		source "$FUNCTIONS_FILE"
	else
    	echo "ERROR: Functions file '$FUNCTIONS_FILE' not found." >&2
    	return 1
	fi
}

function SanityChecker_ExcludesFileExists() {
# Ensure the excludes file exists
	if [ -f "$EXCLUDES_FILE" ]; then
		source "$EXCLUDES_FILE"
	else
    	echo "ERROR: Excludes file '$EXCLUDES_FILE' not found." >&2
    	return 1
	fi
}


# Sanity Checker #
SanityChecker_BatchRun() {
    local dir="$1"
    local pattern="$2"
    if [[ -d "$dir" ]]; then
        echo "${brightwhite} Sourcing files from: ${brightyellow} $dir ${reset}"
	echo "-------------------------------------------------------------------------------------------"
	# Use a glob to find matching files and loop through them
        for file in "$dir"/$pattern; do
            # Check if the glob found actual files (and not just the literal pattern if no files match)
            if [[ -f "$file" ]]; then
                echo "  ${brightyellow} Sourcing: ${brightblue} $file"
                source "$file"
            fi
        done
    else
        echo "Directory not found: $dir"
    fi
}

##################################################################################
# Main Program #                                                                 #
##################################################################################

# LoadColors

SanityChecker_ColorsFileExists
SanityChecker_ExcludesFileExists
SanityChecker_FunctionsFileExists

# SanityChecker RepoSyncTest4.bfunc

echo " "
CheckForDuplicates # New TESTING Dec 2026.

DetermineNumOfExcludes
ProcessExcludesFile
CheckRules_Excludes

# TODO: Add CASE statement for selecting Fedora or Updates
# Do_RepoSync
