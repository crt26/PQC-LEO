#!/bin/bash

# Copyright (c) 2023-2026 Callum Turino
# SPDX-License-Identifier: MIT

# This utility script manages the shared CPU governor lock used by the PQC-LEO testing scripts and system state configurer.
# It is an internal helper sourced by the calling project scripts and is not intended to be run manually.
# The calling script must initialise cpu_governor_lock_held to 0 before first sourcing this script.
#
# The script accepts one command line argument. The supported options are:
# `--acquire` to take or reuse the lock, returning 1 if another test is holding it
# `--release` to release the lock if the calling script acquired it
# `--help` to display the help message

# Declare the global script variables
cpu_governor_lock_file="/tmp/.orig_cpu_governor.lock"
cpu_governor_lock_action=""

#-------------------------------------------------------------------------------------------------------------------------------
function cpu_governor_lock_output_help() {
    # Helper function for outputting the help message to the user.

    # Output the help message for the CPU governor lock controller
    echo "Usage: source cpu_governor_lock_controller.sh [option]"
    echo "Options:"
    echo "--acquire     Take the shared CPU governor lock, returns 1 if another test is holding it"
    echo "--release     Release the shared CPU governor lock if this test is holding it"
    echo "--help        Display the help message"

}

#-------------------------------------------------------------------------------------------------------------------------------
function cpu_governor_lock_parse_args() {
    # Function for parsing the command line arguments passed to the script. Based on the detected argument, the function will
    # set the global action variable that is used to determine which lock function is required.

    # Set the default value for the lock action
    cpu_governor_lock_action=""

    # Ensure that only one option has been passed
    if [[ $# -ne 1 ]]; then
        echo "[ERROR] - Exactly one option is required: --acquire, --release or --help"
        cpu_governor_lock_output_help
        exit 1
    fi

    # Check for the supported options
    case "$1" in

        --acquire)

            # Set the action to acquire the lock
            cpu_governor_lock_action="acquire"
            ;;

        --release)

            # Set the action to release the lock
            cpu_governor_lock_action="release"
            ;;

        *)

            # Output an error message for invalid options and display the help message
            echo "[ERROR] - Invalid option: $1"
            cpu_governor_lock_output_help
            exit 1
            ;;

    esac

}

#-------------------------------------------------------------------------------------------------------------------------------
function acquire_cpu_governor_lock() {
    # Function for taking the shared CPU governor lock without waiting. The function opens the lock file on file descriptor
    # 200 or reuses the descriptor inherited from the parent script so the two scripts can share the same lock.
    # It returns 0 on success or 1 if another process holds the lock.

    # Declare the local variables for tracking lock file creation, the flock status and the file descriptor state
    local lock_file_status=0
    local flock_status=0
    local fd_opened=0

    # Ensure that flock is available before trying to take the lock
    if ! command -v flock > /dev/null; then
        echo "[ERROR] - The flock command is required to configure the CPU governor, please install it and try again." >&2
        exit 1
    fi

    # Open the lock file on file descriptor 200 if it was not inherited from a parent script that is already using the lock file
    if [[ ! /proc/self/fd/200 -ef "$cpu_governor_lock_file" ]]; then

        # Create the lock file with read access for other users if another test has not already created it
        if [ ! -e "$cpu_governor_lock_file" ]; then

            # Create the lock file with read access for other users, suppressing any errors if the file already exists
            (umask 022 && touch -- "$cpu_governor_lock_file") 2>/dev/null
            lock_file_status=$?

            # Report the error if the lock file still does not exist
            if [ "$lock_file_status" -ne 0 ] && [ ! -e "$cpu_governor_lock_file" ]; then
                echo "[ERROR] - Unable to create the CPU governor lock file at $cpu_governor_lock_file." >&2
                exit 1
            fi

        fi

        # Open the lock file for reading so tests under other user accounts can take the same lock
        if ! exec 200<"$cpu_governor_lock_file"; then
            echo "[ERROR] - Unable to open the CPU governor lock file at $cpu_governor_lock_file." >&2
            exit 1
        fi
        fd_opened=1

    fi

    # Try to take the lock without waiting, a dedicated exit status is used to identify the lock being held by another test
    flock -n -E 99 200
    flock_status=$?

    # Close the file descriptor if it was opened here and report that the lock is unavailable if another test is holding the lock
    if [ $flock_status -eq 99 ]; then
        if [ $fd_opened -eq 1 ]; then
            exec 200>&-
        fi
        return 1
    fi

    # Output the error message and exit if the lock could not be taken for any other reason
    if [ $flock_status -ne 0 ]; then
        echo "[ERROR] - Failed to take the CPU governor lock, flock exited with status $flock_status." >&2
        exit 1
    fi

    # Set the flag to indicate that this script owns the lock, an inherited lock stays owned by the parent script that opened it
    if [ $fd_opened -eq 1 ]; then
        cpu_governor_lock_held=1
    fi
    return 0

}

#-------------------------------------------------------------------------------------------------------------------------------
function release_cpu_governor_lock() {
    # Function for releasing the shared CPU governor lock that is used by all of the testing scripts that configure the CPU
    # governor. The function will only release the lock if this test is currently holding it.

    # Release the lock if this test is currently holding it
    if [ "$cpu_governor_lock_held" -eq 1 ]; then
        flock -u 200
        exec 200>&-
        cpu_governor_lock_held=0
    fi

    return 0

}

#-------------------------------------------------------------------------------------------------------------------------------
function cpu_governor_lock_entrypoint() {
    # Main entry point for the CPU governor lock controller utility script. This function is responsible for orchestrating the
    # execution of the script by first ensuring that it has been sourced and parsing the command line arguments, and then calling
    # the relevant lock function based on the detected arguments. The function returns the status of the lock function that was
    # called.

    # Check for the help option and output the help message if it is detected
    if [[ "$#" -eq 1 && "$1" == "--help" ]]; then
        cpu_governor_lock_output_help
        return 0
    fi

    # Ensure that an argument has been passed to the script, as it is required to determine which lock action to take
    if [[ "$#" -ne 1 ]]; then
        echo "[ERROR] - Exactly one option is required: --acquire, --release or --help"
        cpu_governor_lock_output_help
        exit 1
    fi

    # Ensure that the script has been sourced and not executed directly
    if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
        echo "[ERROR] - cpu_governor_lock_controller.sh must be sourced by a testing script and cannot be executed directly."
        exit 1
    fi

    # Ensure that the sourcing script has initialised the lock held flag
    if [[ "$cpu_governor_lock_held" != "0" && "$cpu_governor_lock_held" != "1" ]]; then
        echo "[ERROR] - The cpu_governor_lock_held variable must be initialised to 0 or 1 by the script sourcing cpu_governor_lock_controller.sh."
        exit 1
    fi

    # Parse the command line arguments to determine which lock action to take
    cpu_governor_lock_parse_args "$@"

    # Call the relevant lock function based on the detected action
    if [[ "$cpu_governor_lock_action" == "acquire" ]]; then

        # Ensure that this test is not already holding the lock before taking it
        if [[ "$cpu_governor_lock_held" -eq 1 ]]; then
            echo "[ERROR] - This test is already holding the CPU governor lock, it cannot be acquired again."
            exit 1
        fi

        # Ensure that the lock file path is not a symbolic link or another type of non-regular file
        if [[ -L "$cpu_governor_lock_file" || ( -e "$cpu_governor_lock_file" && ! -f "$cpu_governor_lock_file" ) ]]; then
            echo "[ERROR] - The CPU governor lock path $cpu_governor_lock_file is not a regular file, please remove it and try again."
            exit 1
        fi

        # Take the lock and return the status so the calling script can tell if another test is holding it
        acquire_cpu_governor_lock
        return $?

    else

        # Release the lock if this test is holding it
        release_cpu_governor_lock
        return $?

    fi

}
cpu_governor_lock_entrypoint "$@"
