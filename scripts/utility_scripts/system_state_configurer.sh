#!/bin/bash

# Copyright (c) 2023-2026 Callum Turino
# SPDX-License-Identifier: MIT

# Utility script for configuring and restoring the testing machine system state. It accepts one
# command line argument to set the default state, set custom state values, or restore the original
# configuration. Supports CPU governor and CPU core selection; fan settings are prompted for but
# are not yet applied. This script is intended to be used in conjunction with the energy
# usage testing scripts to ensure a consistent and controlled testing environment for accurate energy 
# usage measurements. Based on the detected command line arguments, the script will either set the system state 
# to a default configuration optimised for testing, or it will prompt the user to input custom values for the system 
# state configuration.

# TODO - Improve the scripts ability to automatically determine which CPU core to use for testing
# TODO - Implement fan control functionality

# Define the global variables
configure_type=""
configure_value_type=""
core_only=0
cpu_governor_lock_held=0 # flag used by the CPU governor lock controller for whether this script is holding the lock (0 = no, 1 = yes)
util_scripts_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Define the default values for the system states
cpu_governor_mode="performance"
fan_mode="max" # options (max|custom)
cpu_core="0"

#-------------------------------------------------------------------------------------------------------------------------------
function output_help() {
    # Helper function for outputting the help message to the user when the --help flag is present or when incorrect arguments 
    # are passed.

    # Output the supported options and their usage to the user
    echo "Usage: system_state_configurer.sh [options]"
    echo "Options:"
    echo "--set-custom      Set custom CPU governor and CPU core values. Fan settings are prompted for but not yet applied."
    echo "--set-default     Set the system state to the default configuration optimised for testing."
    echo "--core-only       Select only the CPU core (requires --set-default or --set-custom)."
    echo "--restore         Restore the saved CPU governor setting."
    echo "--help            Display the help message."

}

#-------------------------------------------------------------------------------------------------------------------------------
function parse_args() {
    # Function for parsing the command line arguments passed to the script. Based on the detected arguments, the function will 
    # set the relevant global flags that are used throughout the setup process.

    # Check if the help flag is passed at any position in the command line arguments
    if [[ "$*" =~ --help ]]; then
        output_help
        exit 0
    fi

    # Loop through the passed command line arguments and check for the supported options
    while [[ $# -gt 0 ]]; do

        case "$1" in

            --set-default)

                # Ensure that configure type is not already set
                if [[ -n "$configure_type" ]]; then
                    echo "[ERROR] - Multiple configuration types detected. Please specify only one configuration type per execution."
                    exit 1
                fi

                # Set the configuration type to default
                configure_type="set"
                configure_value_type="default"
                shift
                ;;

            --set-custom)

                # Ensure that configure type is not already set
                if [[ -n "$configure_type" ]]; then
                    echo "[ERROR] - Multiple configuration types detected. Please specify only one configuration type per execution."
                    exit 1
                fi

                # Set the configuration type to custom
                configure_type="set"
                configure_value_type="custom"
                shift
                ;;


            --core-only)

                # Set the flag to select the CPU core only
                core_only=1
                shift
                ;;

            --restore)

                # Ensure that configure type is not already set
                if [[ -n "$configure_type" ]]; then
                    echo "[ERROR] - Multiple configuration types detected. Please specify only one configuration type per execution"
                    exit 1
                fi

                # Set the configuration type to restore
                configure_type="restore"
                shift
                ;;

            *)

                # Output an error message for any invalid arguments and display the help message
                echo "[ERROR] - Invalid argument detected: $1. Please verify the function call and try again."
                output_help
                exit 1
                ;;

        esac

    done

}

#-------------------------------------------------------------------------------------------------------------------------------
function cpu_core_detector() {
    # Function for selecting the first allowed CPU core for the tests, preferring a core other than CPU 0 when available.

    # TO-DO improve to automatically determine the best CPU core to use based on the system topology

    # Read the allowed CPU list. A range starting at CPU 0 always includes CPU 1.
    target_cpu_core=$(awk '
        $1 == "Cpus_allowed_list:" {
            split($2, cpu_cores, /[,-]/)
            core = cpu_cores[1]
            if ($2 ~ /^0-/) {
                core = 1
            } else if (core == 0 && cpu_cores[2] != "") {
                core = cpu_cores[2]
            }
            print core
            exit
        }
    ' "/proc/$$/status")

    # Ensure that an allowed core was found before proceeding
    if [ -z "$target_cpu_core" ]; then
        echo "[ERROR] - Unable to determine an available CPU core for the tests." >&2
        return 1
    fi

}

#-------------------------------------------------------------------------------------------------------------------------------
function get_custom_cpu_core() {
    # Function for prompting the user to select a CPU core for the tests and validating the selection against the
    # CPU cores available to the current process.

    # Declare the local variables for storing the available CPU cores and the user's selection
    local available_cpu_core_list
    local cpu_core_ranges=()
    local cpu_core_range
    local first_available_core
    local last_available_core
    local user_cpu_core_choice
    local exit_status

    # Get the list of CPU cores available to the current process
    available_cpu_core_list=$(awk '$1 == "Cpus_allowed_list:" { print $2; exit }' "/proc/$$/status")

    # Ensure that the available CPU core list is not empty before proceeding
    if [ -z "$available_cpu_core_list" ]; then
        echo "[ERROR] - Unable to determine the available CPU cores for the tests." >&2
        exit 1
    fi

    # Split the available CPU core list into individual cores and ranges
    IFS=',' read -r -a cpu_core_ranges <<< "$available_cpu_core_list"

    # Prompt the user for a CPU core to run the tests on until a valid value is selected
    while true; do

        # Prompt the user for their response and capture the read status
        read -p "Please enter the CPU core number to run the tests on ($available_cpu_core_list): " user_cpu_core_choice
        exit_status=$?

        # Ensure that the input was read in successfully
        if [ "$exit_status" -ne 0 ] && [ -z "$user_cpu_core_choice" ]; then
            echo "[ERROR] - Unable to read the target CPU core." >&2
            exit 1
        fi

        # Ensure that the entered value is a valid integer
        if ! [[ "$user_cpu_core_choice" =~ ^[0-9]+$ ]]; then
            echo -e "[WARNING] - Invalid input, please enter a valid integer for the CPU core number.\n"
            continue
        fi

        # Loop through each available CPU core or range
        for cpu_core_range in "${cpu_core_ranges[@]}"; do

            # Set the first and last CPU core numbers, using the same number for an individual core
            first_available_core="${cpu_core_range%-*}"
            last_available_core="${cpu_core_range#*-}"

            # Store the target CPU core if the user's selection is within the current range
            if [ "$user_cpu_core_choice" -ge "$first_available_core" ] && [ "$user_cpu_core_choice" -le "$last_available_core" ]; then
                target_cpu_core="$user_cpu_core_choice"
                return 0
            fi

        done

        # Output a warning and prompt the user again if the selected CPU core is unavailable
        echo -e "[WARNING] - Invalid CPU core number entered, please select a core from $available_cpu_core_list.\n"

    done

}

#-------------------------------------------------------------------------------------------------------------------------------
function get_custom_state_values() {
    # Function for prompting the user to input custom values for the system state configurations. The function will prompt the
    # user for the desired CPU governor mode, the CPU core to run the tests on, and the desired fan control mode. The function will
    # validate the user input and set the relevant global variables based on the detected values.

    # Output the current task to the terminal
    echo "Configuring target CPU governor state"

    # Define the valid CPU governors and declare the read exit status
    local valid_governors=("performance" "powersave" "userspace" "ondemand" "conservative" "schedutil")
    local exit_status

    # Prompt the user to select a CPU governor mode until a valid selection is made
    while true; do

        # Output the available options for CPU governor modes to the user
        echo "Please select a CPU governor mode from the following options:"

        option_number=1
        for gov in "${valid_governors[@]}"; do
            echo "$option_number) $gov"
            ((option_number++))
        done

        # Prompt to select the desired CPU governor mode and capture the read exit status
        read -p "Enter the CPU governor mode (1-${#valid_governors[@]}): " cpu_governor_choice
        exit_status=$?

        # Ensure that the input was read in successfully
        if [ "$exit_status" -ne 0 ] && [ -z "$cpu_governor_choice" ]; then
            echo "[ERROR] - Unable to read the CPU governor mode." >&2
            exit 1
        fi

        # Validate the user's selection and set the cpu_governor_mode variable accordingly
        if [[ "$cpu_governor_choice" -ge 1 && "$cpu_governor_choice" -le ${#valid_governors[@]} ]]; then
            cpu_governor_mode="${valid_governors[cpu_governor_choice-1]}"
            break
        else
            echo -e "[WARNING] - Invalid selection for CPU governor mode, please enter a valid option number\n"
        fi
    
    done

    # Prompt the user to select the CPU core for the tests
    get_custom_cpu_core

    # Prompt the user for the desired fan configuration until a valid setting is set
    while true; do

        # Output the available fan speed targets to the user
        echo "Available fan speed targets:"
        echo "1) Max Speed"
        echo "2) Off"

        # Prompt the user to select the desired fan speed target and capture the read exit status
        read -p "Please select the desired fan speed target (1-2): " user_fan_target
        exit_status=$?

        # Ensure that the input was read in successfully
        if [ "$exit_status" -ne 0 ] && [ -z "$user_fan_target" ]; then
            echo "[ERROR] - Unable to read the desired fan speed target." >&2
            exit 1
        fi

        # Ensure that the entered value is a valid integer
        if ! [[ "$user_fan_target" =~ ^[1-2]$ ]]; then
            echo -e "[WARNING] - Invalid input, please enter a valid integer for the fan speed target.\n"
            continue
        fi

        # Determine which fan mode was selected
        case "$user_fan_target" in
        
            1)
                # Set the fan mode to max speed
                fan_mode="max"
                break
                ;;

            2)
                # Set the fan mode to off
                fan_mode="off"
                break
                ;;

            *)
                # Output a warning message for any invalid selections and prompt the user to enter a valid option
                echo -e "[WARNING] - Invalid selection for fan speed target, please enter a valid option number.\n"
                continue
                ;;

        esac

    done

}

#-------------------------------------------------------------------------------------------------------------------------------
function set_cpu_freq() {
    # Function for configuring the CPU frequency scaling governor for the testing machine. The function takes in an argument to 
    # either set the governor to performance mode or restore it to the original setting. When setting to performance mode, 
    # the function saves each CPU's original governor setting to a temp directory for later restoration.

    # Store the passed argument in a local variable and define the SUDO variable based on the current user's permissions
    local action="$1"
    local SUDO=""
    [[ $EUID -ne 0 ]] && SUDO="sudo"

    # Set the path used to save the original CPU governor settings
    local cpu_governor_backup_path="/tmp/.orig_cpu_governor"

    # Declare the variables used to locate each CPU governor file
    local cpu
    local cpu_name
    local cpu_governor_file

    # Validate the requested governor mode when setting a new value
    local requested_governor="$cpu_governor_mode"

    # Determine which action to take based on the passed argument
    case "$action" in

        cpu_governor_set)

            # Ensure that a CPU governor mode was provided before saving the original settings
            if [[ -z "$requested_governor" ]]; then
                echo "[ERROR] - No CPU governor mode was provided."
                exit 1
            fi

            # Ensure that there is a CPU governor file before proceeding
            if [[ ! -f "/sys/devices/system/cpu/cpu0/cpufreq/scaling_governor" ]]; then
                echo "[ERROR] - No CPU governor file found, unable to set CPU frequency scaling governor."
                cpu_gov_set_fail=1
                return 1
            fi

            # Ensure that there is no saved governor setting from an earlier test, the backup is kept for recovery
            if [[ -e "$cpu_governor_backup_path" || -L "$cpu_governor_backup_path" ]]; then
                echo "[ERROR] - A saved CPU governor setting already exists at $cpu_governor_backup_path, the CPU governor has not been changed." >&2
                echo "[NOTICE] - Use the --restore flag to recover the original CPU governor setting before configuring it again." >&2
                exit 1
            fi

            # Save the original governor for each CPU if there is no existing backup
            if [[ ! -e "$cpu_governor_backup_path" ]]; then

                # Create a temporary directory to store the CPU governor settings
                local temp_backup_dir
                if ! temp_backup_dir=$(mktemp -d "${cpu_governor_backup_path}.XXXXXX"); then
                    echo "[ERROR] - Failed to create the CPU governor backup directory." >&2
                    exit 1
                fi

                # Loop through the CPUs and save the current governor for each CPU that has a governor file
                for cpu in /sys/devices/system/cpu/cpu[0-9]*; do

                    # Skip CPUs that do not have a governor file
                    cpu_governor_file="$cpu/cpufreq/scaling_governor"
                    if [[ ! -f "$cpu_governor_file" ]]; then
                        continue
                    fi

                    # Use the CPU directory name as the filename for its saved governor
                    cpu_name=$(basename "$cpu")

                    # Save the original governor and discard the incomplete backup if the write fails
                    if ! cat "$cpu_governor_file" > "$temp_backup_dir/$cpu_name"; then
                        echo "[ERROR] - Failed to save the original CPU governor setting for $cpu_name." >&2
                        rm -rf -- "$temp_backup_dir"
                        exit 1
                    fi

                done

                # Save the run ID so the test script can identify its own backup during cleanup
                if [[ -n "$CPU_GOVERNOR_BACKUP_OWNER" ]] && ! printf '%s\n' "$CPU_GOVERNOR_BACKUP_OWNER" > "$temp_backup_dir/owner"; then
                    echo "[ERROR] - Failed to save the CPU governor backup owner." >&2
                    rm -rf -- "$temp_backup_dir"
                    exit 1
                fi

                # Move the completed backup into place before setting the new governor
                if ! mv -T "$temp_backup_dir" "$cpu_governor_backup_path"; then
                    echo "[ERROR] - Failed to save the original CPU governor settings." >&2
                    rm -rf -- "$temp_backup_dir"
                    exit 1
                fi

            fi

            # Output the requested CPU governor mode before applying it
            echo "Setting CPU governor to $requested_governor..."

            # Loop through the CPUs that have a governor file
            for cpu in /sys/devices/system/cpu/cpu[0-9]*; do

                # Skip CPUs that do not have a governor file
                cpu_governor_file="$cpu/cpufreq/scaling_governor"
                if [[ ! -f "$cpu_governor_file" ]]; then
                    continue
                fi

                # Set the CPU governor and record any failures so restoration can be attempted
                echo "$requested_governor" | $SUDO tee "$cpu_governor_file" > /dev/null || cpu_gov_set_fail=1

            done

            # Return an error if any CPU governor could not be set
            if [[ "$cpu_gov_set_fail" -ne 0 ]]; then
                echo "[ERROR] - Failed to set one or more CPU governor values."
                return 1
            fi
            ;;

        cpu_governor_restore)

            # Skip restoration if the test script did not create the saved governor backup
            if [[ -n "$CPU_GOVERNOR_BACKUP_OWNER" ]] && ! grep -Fxq -- "$CPU_GOVERNOR_BACKUP_OWNER" "$cpu_governor_backup_path/owner" 2>/dev/null; then
                return 0
            fi

            # Declare the flag for failed restoration and the path to each CPU's saved governor
            local restore_fail=0
            local cpu_governor_backup_file

            # Check for a backup directory containing the original CPU governor settings
            if [[ -d "$cpu_governor_backup_path" ]]; then

                echo -e "\nRestoring the original CPU governor settings..."

                # Loop through the saved governor files and restore the corresponding CPUs
                for cpu_governor_backup_file in "$cpu_governor_backup_path"/cpu[0-9]*; do

                    # Find the CPU governor file using the CPU name stored in the backup filename
                    cpu_name=$(basename "$cpu_governor_backup_file")
                    cpu_governor_file="/sys/devices/system/cpu/$cpu_name/cpufreq/scaling_governor"

                    # Record the failure and continue restoring the other CPU governors
                    if ! $SUDO tee "$cpu_governor_file" < "$cpu_governor_backup_file" > /dev/null; then
                        restore_fail=1
                    fi

                done

            elif [[ -f "$cpu_governor_backup_path" ]]; then

                # Read in the original governor setting from an older backup file that contains one setting for all CPUs
                local orig
                orig=$(cat "$cpu_governor_backup_path")

                # Restore the CPU governor to the original setting for all CPUs
                echo -e "\nRestoring CPU governor to $orig..."
                for cpu in /sys/devices/system/cpu/cpu[0-9]*; do

                    # Skip CPUs that do not have a governor file
                    cpu_governor_file="$cpu/cpufreq/scaling_governor"
                    if [[ ! -f "$cpu_governor_file" ]]; then
                        continue
                    fi

                    # Apply the saved governor to this CPU and record any restore failure
                    echo "$orig" | $SUDO tee "$cpu_governor_file" > /dev/null || restore_fail=1

                done

            else

                # Report that there is no backup available to restore
                echo "[ERROR] - No saved governor state found!"
                return 1

            fi

            # Keep the backup if any CPU governor could not be restored
            if [[ "$restore_fail" -ne 0 ]]; then
                echo "[ERROR] - Failed to restore one or more CPU governor values."
                return 1
            fi

            # Remove the backup after restoration
            rm -r -- "$cpu_governor_backup_path"
            ;;

        *)

            # Output that an invalid argument was passed to the function and provide usage instructions
            echo "[ERROR] - Invalid argument passed to set_cpu_freq function, please verify the function call and try again."
            exit 1
            ;;

    esac

}

#-------------------------------------------------------------------------------------------------------------------------------
function sys_state_modifier_entrypoint() {
    # Main entry point for the system state modifier script. This function is responsible for orchestrating the execution of the 
    # script by first parsing the command line arguments and then calling the relevant helper functions to modify the system state 
    # based on the detected arguments.

    # Declare the system state configure function fail flags
    cpu_gov_set_fail=0
    fan_control_set_fail=0
    lock_controller="$util_scripts_dir/cpu_governor_lock_controller.sh"
    lock_taken=0
    final_status=0

    # Ensure that arguments have been passed to the script and parse them
    if [[ $# -gt 0 ]]; then
        parse_args "$@"
    else
        echo "[ERROR] - No arguments passed to system_state_configurer.sh"
        output_help
        exit 1
    fi

    # Ensure that core-only selection is used with default or custom settings
    if [[ "$core_only" -eq 1 && "$configure_type" != "set" ]]; then
        echo "[ERROR] - The --core-only flag requires --set-default or --set-custom."
        exit 1
    fi

    # Take the shared CPU governor lock before prompting for values if the CPU governor will be changed or restored
    if [[ "$configure_type" == "restore" || ( "$configure_type" == "set" && "$core_only" -eq 0 ) ]]; then

        # Ensure that the lock controller script is available before the CPU governor is changed or restored
        if [[ ! -f "$lock_controller" || ! -r "$lock_controller" ]]; then
            echo "[ERROR] - CPU governor lock controller script not found or not readable at $lock_controller, please check the project files and try again." >&2
            exit 1
        fi

        # Take the shared lock without waiting, the controller returns 1 if another test is holding it
        if ! source "$lock_controller" --acquire; then
            echo "[ERROR] - Another test is currently configuring the CPU governor, so it cannot be changed or restored right now." >&2
            exit 1
        fi
        lock_taken=1

    fi

    # Get the custom values from the user based on the configuration flags
    if [[ "$configure_type" == "set" && "$configure_value_type" == "custom" ]]; then

        # Determine whether to prompt the user for only the CPU core or for all custom values
        if [[ "$core_only" -eq 1 ]]; then
            get_custom_cpu_core
        else
            get_custom_state_values
        fi

    fi

    # Run the system state modifications based on the detected configuration type and value type
    if [[ "$configure_type" == "set" ]]; then

        # Select the default CPU core before changing the CPU governor
        if [[ "$configure_value_type" == "default" ]]; then
            cpu_core_detector || exit 1
        fi

        # Configure the CPU governor when full system state configuration is requested
        if [[ "$core_only" -eq 0 ]]; then
            set_cpu_freq "cpu_governor_set"
        fi

        # If the any of the system state configuration functions failed, restore the original state for the function that did not fail if any
        if [[ "$cpu_gov_set_fail" -eq 1 ]]; then
            echo "[ERROR] - Failed to set CPU governor mode, attempting to restore the original CPU governor setting..."
            set_cpu_freq "cpu_governor_restore"
            exit 1
        
        elif [[ "$fan_control_set_fail" -eq 1 ]]; then
            echo "[ERROR] - Failed to set fan control mode, attempting to restore CPU governor setting..."
            set_cpu_freq "cpu_governor_restore"
            exit 1

        fi

        # Export the target_cpu_core value
        printf 'TARGET_CPU_CORE=%s\n' "$target_cpu_core"
        
        # TO-DO add fan control function call here when implemented

    elif [[ "$configure_type" == "restore" ]]; then
        set_cpu_freq "cpu_governor_restore"
        final_status=$?

        # TO-DO add fan control restoration function call here when implemented
    fi

    # Release the shared CPU governor lock if it was taken, a lock inherited from a calling test script is left held
    if [[ "$lock_taken" -eq 1 ]]; then
        source "$lock_controller" --release
    fi

    # Return the status of the restore so a failed restoration is reported to the calling script
    exit "$final_status"

}
sys_state_modifier_entrypoint "$@"
