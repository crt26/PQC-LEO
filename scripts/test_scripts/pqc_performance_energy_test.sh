#!/bin/bash

# Copyright (c) 2023-2026 Callum Turino
# SPDX-License-Identifier: MIT

# Script for controlling the automated PQC computational performance energy benchmarking. It accepts test parameters
# from the user and executes the comp_energy_tester binary after configuring the required environment and system state.
# The script accepts command line arguments to indicate that the user wishes to make use of the customisation options 
# that are available within the energy testing components of the PQC-LEO framework. If these flags are set, the script
# will call the relevant sub-scripts with the required flags to enable the customisation options.

# Declare global script variables
sys_state_configure_flag="--set-default" # options (--set-default (default method) | --set-custom)
CPU_GOVERNOR_BACKUP_OWNER=""
cpu_governor_lock_held=0 # flag for whether this test is holding the shared CPU governor lock (0 = no, 1 = yes)
trap_cleanup_done=0
custom_flags=()

#-------------------------------------------------------------------------------------------------------------------------------
function output_help() {
    # Helper function for outputting the help message to the user when the --help flag is present or when incorrect arguments 
    # are passed.

    # Output the supported options and their usage to the user
    echo "Usage: pqc_performance_energy_test.sh [options]"
    echo "Options:"
    echo "--use-custom-sys-state                        Used to indicate that custom system state values should be set for the test instead of the default values"
    echo "--use-custom-eng-control-ports                Enable the use of custom network control ports for energy testing control signalling"
    echo "--energy-baseline-duration=<TIME>             Baseline measurement duration in positive whole seconds (default: 60)"
    echo "--set-signing-message-length=<BYTES>          Set the length of the signing message in bytes (default: 50)"
    echo "--custom-energy-control-reply-timeout=<MS>    Set how long the tester waits for control replies from the collector (default: 30000 ms, 0 waits indefinitely)"
    echo "--help                                        Display the help message"
    
}

#-------------------------------------------------------------------------------------------------------------------------------
function get_user_yes_no() {
    # Helper function to prompt the user for a yes or no response. The function loops until a valid response ('y' or 'n') is 
    # provided and sets the global variable 'user_y_n_response' to 1 for 'yes' and 0 for 'no'.

    # Store the user prompt and declare the read exit status
    local user_prompt="$1"
    local exit_status

    # Get the user input for the yes or no question
    while true; do

        # Clear the previous response, prompt the user and capture the read exit status
        user_input=""
        read -p "$user_prompt (y/n): " user_input
        exit_status=$?

        # Ensure that the input was read in successfully
        if [ "$exit_status" -ne 0 ] && [ -z "$user_input" ]; then
            echo "[ERROR] - Unable to read a response. Exiting the test." >&2
            exit 1
        fi

        # Validate the input and set the response
        case $user_input in

            [Yy]* )
                user_y_n_response=1
                break
                ;;

            [Nn]* )
                user_y_n_response=0
                break
                ;;

            * )
                echo -e "Please answer y or n\n"
                ;;

        esac

    done

}

#-------------------------------------------------------------------------------------------------------------------------------
function parse_args() {
    # Function for parsing the command line arguments passed to the script. Based on the detected arguments, the function will 
    # configure the setup process and collect the flags to pass to the tester.

    # Check if the help flag is passed at any position in the command line arguments
    for arg in "$@"; do
        if [[ "$arg" == --help ]]; then
            output_help
            exit 0
        fi
    done

    # Loop through the passed command line arguments and check for the supported options
    while [[ $# -gt 0 ]]; do

        # Check if the argument is a valid option, then shift to the next argument
        case "$1" in

            --energy-baseline-duration=*)

                # Extract the value after the '=' sign in the command line argument
                energy_baseline_duration="${1#*=}"

                # Ensure that the energy baseline duration is a positive integer
                if [[ ! "$energy_baseline_duration" =~ ^[1-9][0-9]*$ ]]; then
                    echo -e "\n[ERROR] - Baseline duration must be a positive integer in seconds." >&2
                    exit 1
                fi

                # Append the argument to the custom_flags array to pass to the tester
                custom_flags+=("$1")

                shift
                ;;

            --use-custom-sys-state)

                # Set the system state configuration flag to indicate that custom system state values should be set for the test
                sys_state_configure_flag="--set-custom"
                shift
                ;;

            --use-custom-eng-control-ports)

                # Append the argument to the custom_flags array to pass to the tester
                custom_flags+=("$1")
                shift
                ;;

            --set-signing-message-length=*)

                # Extract the value after the '=' sign in the command line argument
                signing_message_length="${1#*=}"

                # Ensure that the signing message length is a positive integer
                if [[ ! "$signing_message_length" =~ ^[1-9][0-9]*$ ]]; then
                    echo -e "\n[ERROR] - Signing message length must be a positive integer in bytes." >&2
                    exit 1
                fi

                # Append the argument to the custom_flags array to pass to the tester
                custom_flags+=("$1")

                # Output notice on the use of the custom signing message length
                echo -e "\n[NOTICE] - Custom signing message length set to $signing_message_length bytes. This may affect the energy testing results.\n"
                shift
                ;;

            --custom-energy-control-reply-timeout=*)

                # Extract the timeout value and check that it fits the tester's integer range
                local reply_timeout_ms="${1#*=}"
                if [[ ! "$reply_timeout_ms" =~ ^0*([0-9]{1,10})$ ]] || (( 10#${BASH_REMATCH[1]} > 2147483647 )); then
                    echo "[ERROR] - Control reply timeout must be an integer between 0 and 2147483647 milliseconds." >&2
                    exit 1
                fi

                # Pass the timeout using the computational energy tester's option name
                custom_flags+=("--custom-control-reply-timeout=$reply_timeout_ms")
                shift
                ;;

            *)

                # Output an error message for invalid arguments and exit the script
                echo -e "[ERROR] - Invalid argument: $1\n"
                output_help
                exit 1
                ;;

        esac
    
    done

}

#-------------------------------------------------------------------------------------------------------------------------------
function setup_env() {
    # Function for setting up the basic global variables for the script. This includes setting the root directory, the global 
    # library paths for the test suite, and creating the algorithm arrays. The function establishes the root path by determining 
    # the path of the script and using this, determines the root directory of the project.
        
    # Determine the directory that the script is being run from
    script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

    # Try and find the .pqc_leo_dir_marker.tmp file to determine the project's root directory
    current_dir="$script_dir"

    # Continue moving up the directory tree until the .pqc_leo_dir_marker.tmp file is found
    while true; do

        # Check if the .pqc_leo_dir_marker.tmp file is present
        if [ -f "$current_dir/.pqc_leo_dir_marker.tmp" ]; then
            root_dir="$current_dir"
            break
        fi

        # Move up a directory and store the new path
        current_dir=$(dirname "$current_dir")

        # If the system's root directory is reached and the file is not found, exit the script
        if [ "$current_dir" == "/" ]; then
            echo -e "Root directory path file not present, please ensure the path is correct and try again."
            exit 1
        fi

    done

    # Declare the main directory path variables based on the project's root dir
    libs_dir="$root_dir/lib"
    tmp_dir="$root_dir/tmp"
    test_data_dir="$root_dir/test_data"
    test_scripts_path="$root_dir/scripts/test_scripts"
    util_scripts="$root_dir/scripts/utility_scripts"

    # Ensure that the CPU governor lock controller utility script is present before proceeding
    if [ ! -f "$util_scripts/cpu_governor_lock_controller.sh" ] || [ ! -r "$util_scripts/cpu_governor_lock_controller.sh" ]; then
        echo -e "[ERROR] - CPU governor lock controller script not found or is not readable at $util_scripts/cpu_governor_lock_controller.sh, please check the project files and try again."
        exit 1
    fi

    # Declare the global library directory path variables
    openssl_path="$libs_dir/openssl_4.0.3"
    provider_path="$libs_dir/oqs_provider/lib"
    provider_flags="-provider-path $provider_path -provider default -provider oqsprovider"

    # If the use PQC-LEO OpenSSL build with energy testing flag is present, set the OpenSSL path to the PQC-LEO OpenSSL build
    if [ -f "$tmp_dir/energy_tools_pqc_leo_openssl.flag" ]; then

        # Check if the PQC-LEO OpenSSL build is present before proceeding, if not output an error message and exit the script
        if [ ! -d "$openssl_path" ]; then
            echo -e "[ERROR] - PQC-LEO OpenSSL build not found, please ensure the build is present and try again."
            exit 1
        fi

        # Use the same lib64-then-lib selection order as the energy-tool makefiles
        if [[ -f "$openssl_path/lib64/libcrypto.so" ]]; then
            openssl_lib_path="$openssl_path/lib64"

        elif [[ -f "$openssl_path/lib/libcrypto.so" ]]; then
            openssl_lib_path="$openssl_path/lib"

        else
            echo "[ERROR] - Selected OpenSSL installation does not contain libcrypto.so: $openssl_path"
            exit 1

        fi

        # Export the LD_LIBRARY_PATH to include the OpenSSL lib directory for the collector binary
        export LD_LIBRARY_PATH="$openssl_lib_path${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"

    fi

    # Define the temp cert/key storage directory path
    temp_test_storage="$tmp_dir/energy_test_certs"

    # Ensure that the temp cert/key storage directory is present and empty
    if [[ -d "$temp_test_storage" ]]; then
        rm -rf "$temp_test_storage"
    fi
    mkdir -p "$temp_test_storage"

    # Define path to energy testing util scripts
    energy_collector_path="$libs_dir/energy_collector"
    comp_tester_path="$libs_dir/comp_energy_tester"
    comp_tester_bin="$comp_tester_path/build/bin/comp_energy_tester"

    # Ensure that the energy tools are built
    if [ ! -d "$energy_collector_path" ]; then
        echo -e "[ERROR] - Energy collector tools not built, please build the tools before running the energy tests."
        exit 1
    fi

}

#-------------------------------------------------------------------------------------------------------------------------------
function sys_state_configure() {
    # Function for configuring the system state for the performance energy test. The function will call the system state configurer 
    # utility script with the relevant flags based on the stage of the test (start or end) and the global configuration flag for the 
    # system state. Depending on whether the user has chosen to use the default state or custom state, the utility script will be called 
    # with the relevant flags. A trap is set to call this function with the "test_end" argument to restore the system state back to 
    # its original configuration.

    # Store the passed argument in a local variable
    local config_stage="$1"
    local restore_status=0
    local state_file="/tmp/.orig_cpu_governor"
    local state_out=""
    local exit_status=0
    local core_only_flag=()
    local governor_skip_reason=""

    # Determine which configuration actions to take based on the passed argument
    if [[ "$config_stage" == "test_start" ]]; then

        # Take control of the shared CPU governor lock to prevent other tests from changing the CPU governor while this test is running
        if ! source "$util_scripts/cpu_governor_lock_controller.sh" --acquire; then
            governor_skip_reason="lock"
        fi

        # Check for a saved governor setting from an earlier test and release the lock if one is found
        if [ -z "$governor_skip_reason" ] && [[ -e "$state_file" || -L "$state_file" ]]; then
            source "$util_scripts/cpu_governor_lock_controller.sh" --release
            governor_skip_reason="backup"
        fi

        # Check if the CPU governor cannot be configured due to another test holding the lock or an existing saved governor setting
        if [ -n "$governor_skip_reason" ]; then

            # Output the reason that the CPU governor cannot be configured to the user
            if [ "$governor_skip_reason" == "lock" ]; then
                echo -e "\n[WARNING] - Another test is currently configuring the CPU governor, so it cannot be configured for this test."
                echo -e "[WARNING] - The other test may restore the original governor while this test is still running."

            else
                echo -e "\n[WARNING] - A saved CPU governor setting from an earlier test already exists at $state_file, so the CPU governor cannot be configured for this test."
                echo -e "[NOTICE] - The saved setting has been kept so it can be recovered using the system state configurer utility with the --restore flag."

            fi

            # Read the current governor on CPU 0 and capture the exit status
            local current_cpu_governor
            current_cpu_governor=$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor 2>/dev/null)
            exit_status=$?

            # Display the current governor on CPU 0 if it is accessible
            if [ "$exit_status" -eq 0 ] && [ -n "$current_cpu_governor" ]; then
                echo -e "[NOTICE] - CPU 0 is currently using the $current_cpu_governor governor.\n"
            else
                echo -e "[WARNING] - Unable to read the current governor on CPU 0.\n"
            fi

            # Prompt the user to decide whether to continue with the current CPU governor and select a CPU core for the test
            get_user_yes_no "Do you wish to continue with the current CPU governor and select a CPU core for this test?"

            # Determine whether to continue or exit based on the user's response
            if [ "$user_y_n_response" -eq 0 ]; then
                exit 0
            fi

            # Define the core_only_flag to indicate that only the CPU core should be set, not the governor
            core_only_flag=(--core-only)

        fi

        # Set the backup owner before configuring the governor when full system state configuration is requested
        if [ "${#core_only_flag[@]}" -eq 0 ]; then
            export CPU_GOVERNOR_BACKUP_OWNER="$$-$RANDOM"
        fi

        # Set the system state and capture the target CPU core whilst displaying the util script's prompts and messages
        state_out="$(set -o pipefail; "$util_scripts/system_state_configurer.sh" "$sys_state_configure_flag" "${core_only_flag[@]}" | tee >(cat >&2))"
        exit_status=$?

        # Check that there was no errors with setting the system state
        if [ $exit_status -ne 0 ]; then

            # Output the error message to the user
            echo -e "[ERROR] - Failed to set system state for the test, please check the output above.\n"

            # Ask the user if they wish to continue with the test despite the failure to set the system state
            get_user_yes_no "Do you wish to continue with the test despite the failure to set the system state?"

            # Determine whether to continue or exit based on the user's response
            if [ "$user_y_n_response" -eq 1 ]; then

                # Restore the governor before continuing if the utility left a saved setting after the failure
                sys_state_configure "test_end" || exit 1

                # Output the warning and select an available CPU core using the default settings
                echo -e "Continuing with the test, but results may be inaccurate due to incorrect system state configuration.\n"
                state_out=$("$util_scripts/system_state_configurer.sh" --set-default --core-only) || exit 1

            else

                # Output the message to the user and exit the script
                echo -e "Exiting the test, please resolve the system state configuration issue and try again."
                exit 1

            fi
            
        fi

        # Extract the TARGET_CPU_CORE value from the output
        TARGET_CPU_CORE=$(echo "$state_out" | awk -F'=' '/^TARGET_CPU_CORE=/{print $2; exit}')

        # Ensure that the TARGET_CPU_CORE value is a valid integer before exporting it as an environment variable
        if ! [[ "$TARGET_CPU_CORE" =~ ^[0-9]+$ ]]; then
            echo "[ERROR] - Failed to parse TARGET_CPU_CORE from system_state_configurer output." >&2
            echo "[DEBUG] - Raw output: $state_out" >&2
            exit 1
        fi

    elif [[ "$config_stage" == "test_end" ]]; then

        # Skip restore if this test did not request a governor change
        if [ -z "$CPU_GOVERNOR_BACKUP_OWNER" ]; then

            # Release the shared CPU governor lock if this test is still holding it
            source "$util_scripts/cpu_governor_lock_controller.sh" --release
            echo -e "\n"
            return 0
            
        fi

        # Restore the CPU frequency scaling governor to the original setting
        "$util_scripts/system_state_configurer.sh" --restore
        restore_status=$?

        # Release the shared CPU governor lock now that the restore has been attempted
        source "$util_scripts/cpu_governor_lock_controller.sh" --release

        # Check if the restore was successful, if not output an error message and return a non-zero exit status
        if [ $restore_status -ne 0 ]; then
            echo "[ERROR] - Failed to restore system state." >&2
            return 1
        fi

        # Clear the CPU governor backup owner after restoration
        CPU_GOVERNOR_BACKUP_OWNER=""
        
    else
        echo -e "[ERROR] - Invalid argument passed to sys_state_configure function, please check the code and try again."
        exit 1
        
    fi

}

#-------------------------------------------------------------------------------------------------------------------------------
function trap_handler() {
    # Function for handling the traps set for EXIT, INT, and TERM signals. The function takes a single argument which indicates 
    # the type of trap that was triggered (exit or interrupt). The function ensures that the system state is restored to its default 
    # configuration when the script exits, whether this is due to normal completion or an interrupt signal.

    # Preserve the script's exit status so trap cleanup does not hide command failures
    local prior_exit_status=$?

    # Store the passed trap handler flag
    local trap_handler_flag="$1"
    local cleanup_status=0

    # Prevent duplicate cleanup when INT/TERM is followed by EXIT
    if [ "$trap_cleanup_done" -eq 1 ]; then
        if [ "$trap_handler_flag" == "interrupt" ]; then
            exit 130
        fi
        return 0
    fi
    trap_cleanup_done=1

    # Disable traps during cleanup to avoid recursive trap execution
    trap - EXIT INT TERM

    # Restore the system state to its default setting
    sys_state_configure "test_end"
    cleanup_status=$?

    # If the handler flag is an INT or TERM, force exit of the script is needed
    if [ "$trap_handler_flag" == "interrupt" ]; then
        exit 130
    fi

    if [ "$prior_exit_status" -eq 0 ] && [ "$cleanup_status" -ne 0 ]; then
        exit "$cleanup_status"
    fi

    return "$prior_exit_status"
    
}

#-------------------------------------------------------------------------------------------------------------------------------
function main() {
    # Main function for controlling the automated PQC computational performance energy testing process.

    # Display the welcome message to the terminal
    echo "###############################"
    echo "PQC Computational Energy Tester"
    echo -e "###############################"

    # Check if any arguments have been passed to the script and parse them if so
    if [[ "$#" -gt 0 ]]; then
        parse_args "$@"
    fi
    
    # Setup the environment for the script and get testing options
    setup_env

    # Set traps before state changes so cleanup runs even if configuration exits early
    trap 'trap_handler "exit"' EXIT
    trap 'trap_handler "interrupt"' INT TERM

    # Configure the system state
    sys_state_configure "test_start"

    # Output the CPU core and its current governor for the tests to the user
    local current_cpu_governor
    current_cpu_governor=$(cat "/sys/devices/system/cpu/cpu$((10#$TARGET_CPU_CORE))/cpufreq/scaling_governor" 2>/dev/null)
    echo -e "\n[NOTICE] - Using CPU core $TARGET_CPU_CORE with CPU governor ${current_cpu_governor:-unknown} for the tests\n"

    # Ensure that the comp energy tester binary is present before attempting to run the test
    if [ ! -f "$comp_tester_bin" ]; then
        echo -e "[ERROR] - Comp energy tester binary not found, please verify environment setup"
        exit 1
    fi

    # Pass the requested overrides and skip the tester's duplicate welcome banner.
    taskset -c "$TARGET_CPU_CORE" "$comp_tester_bin" -s "${custom_flags[@]}"
    exit_status=$?

    # Check the exit status of the tester and output an appropriate message to the user
    if [ $exit_status -ne 0 ]; then
        echo -e "[ERROR] - Comp energy tester exited with status $exit_status, please check the output above for details."
        exit $exit_status
    fi
    
}
main "$@"
