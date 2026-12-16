#!/bin/bash

# Copyright (c) 2023-2026 Callum Turino
# SPDX-License-Identifier: MIT

# Script for controlling the automated PQC computational performance benchmarking. It accepts test parameters 
# from the user and executes the relevant benchmarking binaries to perform speed and memory tests (via the Liboqs library).
# The script also handles the organisation and storage of results, ensuring they are saved in the appropriate 
# directories based on the assigned machine number.

#-------------------------------------------------------------------------------------------------------------------------------
function output_help() {
    # Helper function for outputting the help message to the user when the --help flag is present or when incorrect arguments 
    # are passed.

    # Output the supported options and their usage to the user
    echo "Usage: pqc_performance_test.sh [options]"
    echo "Options:"
    echo "  --disable-result-parsing       Disable the result parsing for the test suite."
    echo "  --configure-system-state       Set the default CPU governor and select a CPU core for the speed tests."
    echo "  --use-custom-sys-state         Select a custom CPU governor and speed test core (requires --configure-system-state)."
    echo "  --help                         Display this help message."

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
    # set the relevant global flags that are used throughout the setup process.

    # Check if the help flag is passed at any position in the command line arguments
    if [[ "$*" =~ --help ]]; then
        output_help
        exit 0
    fi

    # Loop through the passed command line arguments and check for the supported options
    while [[ $# -gt 0 ]]; do

        # Check if the argument is a valid option, then shift to the next argument
        case "$1" in

            --disable-result-parsing)

                # Output the warning message to the user
                echo -e "\n[WARNING] - Result parsing disabled, results will need to be parsed manually\n"

                # Confirm with the user if they wish to proceed with the parsing disabled
                get_user_yes_no "Are you sure you want to continue with result parsing disabled?"

                # Determine the next action based on the user's response
                if [ $user_y_n_response -eq 1 ]; then
                    echo "[NOTICE] - Continuing with result parsing disabled"
                    parse_results=0
                else
                    echo "[NOTICE] - Continuing with result parsing enabled"
                    parse_results=1
                fi

                # Output newline for formatting
                echo -e "\n"

                shift
                ;;

            --configure-system-state)

                # Set the global flag to indicate the system state should be configured
                configure_sys_state=1
                shift
                ;;

            --use-custom-sys-state)

                # Set the flags to indicate that a custom system state is desired
                use_custom_sys_state=1
                sys_state_configure_flag="--set-custom"
                shift
                ;;

            *)

                # Output an error message if an unknown option is passed
                echo "[ERROR] - Unknown option: $1"
                output_help
                exit 1
                ;;

        esac

    done

    # Ensure that if the user wants to use a custom sys state, that the configure sys state flag is also true
    if [[ $use_custom_sys_state -eq 1 && $configure_sys_state -ne 1 ]]; then
        echo -e "\n[ERROR] - The --configure-system-state flag must be passed when using --use-custom-sys-state"
        exit 1
    fi

    # Determine which notice needs to be printed for the configuration of system state
    if [[ $configure_sys_state -eq 1 && $use_custom_sys_state -eq 0 ]]; then
        echo -e "[NOTICE] - The system performance state will be modified for the testing\n"
    elif [[ $configure_sys_state -eq 1 && $use_custom_sys_state -eq 1 ]]; then
        echo -e "[NOTICE] - Custom system performance state values will be used for the testing\n"
    fi

}

#-------------------------------------------------------------------------------------------------------------------------------
function enable_arm_pmu() {
    # Function for enabling the ARM PMU and allowing it to be used in user space. The function will also check if the system is 
    # a Raspberry Pi and install the Pi kernel headers if they are not already installed. The function will then enable the PMU 
    # and set the enabled_pmu flag.

    # Checking if the system is a Raspberry Pi and install the Pi kernel headers
    if ! dpkg -s "raspberrypi-kernel-headers" >/dev/null 2>&1; then
        sudo apt-get update
        sudo apt-get install raspberrypi-kernel-headers
    fi

    # Clean the previous build files before cloning the repository
    if [ -d "$libs_dir/pqax" ]; then
        rm -rf "$libs_dir/pqax"
    fi

    # Move into the libs directory and clone the pqax repository if missing
    cd "$libs_dir"
    git clone --branch main https://github.com/mupq/pqax.git
    cd "$libs_dir/pqax/enable_ccr"

    # Ensure that the clone was successful
    if [ ! -d "$libs_dir/pqax" ]; then
        echo -e "\n[ERROR] - PQAX clone failed, to ensure a clean environment, it is best to re-run the main setup script\n"
        exit 1
    fi

    # Enable user space access to the ARM PMU
    make
    make_status=$?
    make install
    make_install_status=$?
    cd $root_dir

    # Check if the make and make install commands were successful
    if [ "$make_status" -ne 0 ] || [ "$make_install_status" -ne 0 ]; then
        echo -e "\n[ERROR] - PMU build failed, please check the system and try again\n"
        exit 1
    fi

    # Ensure that the system has user access to the ARM PMU
    if ! lsmod | grep -q 'enable_ccr'; then

        # Output to the user that the PMU access was not enabled
        echo "[ERROR] - The enable_ccr module is not loaded, could not enable PMU access"
        echo "Please re-run the main setup script to ensure a clean environment"
        exit 1

    fi

}

#-------------------------------------------------------------------------------------------------------------------------------
function resolve_arm_pmu_access() {
    # Function for resolving ARM PMU access issues. Checks if PQAX is installed and attempts to enable PMU access. Falls back 
    # to a clean installation if necessary.

    # Check if a PQAX install is already present, and if not, call the function to enable it
    if [ -d "$libs_dir/pqax" ]; then

        # Output the current task to the terminal
        echo -e "\nPQAX already built, attempting to enable PMU access"

        # Attempt to reload the PQAX kernel module
        cd "$libs_dir/pqax/enable_ccr"
        sudo rmmod enable_ccr 2>/dev/null
        sudo insmod enable_ccr.ko 2>/dev/null
        cd "$root_dir"

        # Ensure that the system has user access to the ARM PMU
        if lsmod | grep -q 'enable_ccr'; then
            echo -e "\nPMU access enabled successfully\n"

        else
            echo -e "\n[WARNING] - ARM PMU access not enabled using current build, attempting to resolve the issue with a clean install..."
            sleep 2
            enable_arm_pmu
            
        fi

    else

        # If PQAX is not present, call the function to enable it
        enable_arm_pmu

    fi
    
}

#-------------------------------------------------------------------------------------------------------------------------------
function trap_handler() {
    # Function for handling the traps set for EXIT, INT, and TERM signals. The function takes a single argument which indicates
    # the type of trap that was triggered (exit or interrupt). The function ensures that the system state is restored to its
    # original configuration when the script exits, whether this is due to normal completion or an interrupt signal.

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

    # Restore the system state to its original setting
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
function sys_state_configure() {
    # Function for configuring the system state for the computational performance test. The function will call the system state configurer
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

        # Set traps before the lock is taken or the state is changed so cleanup runs even if configuration exits early
        trap 'trap_handler "exit"' EXIT
        trap 'trap_handler "interrupt"' INT TERM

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

        # Check that there were no errors with setting the system state
        if [ $exit_status -ne 0 ]; then

            # Output the error message to the user
            echo -e "[ERROR] - Failed to set system state for the test, please check the output above.\n"

            # Ask the user if they wish to continue with the test despite the failure to set the system state
            get_user_yes_no "Do you wish to continue with the test despite the failure to set the system state?"

            # Determine whether to continue or exit based on the user's response
            if [ "$user_y_n_response" -eq 1 ]; then

                # Restore the governor before continuing if the utility left a saved setting after the failure
                if [ -e "$state_file" ]; then
                    sys_state_configure "test_end" || exit 1
                fi

                # Output the warning and select an available CPU core using the default settings
                echo -e "Continuing with the test, but results may be inaccurate due to incorrect system state configuration.\n"
                CPU_GOVERNOR_BACKUP_OWNER=""
                source "$util_scripts/cpu_governor_lock_controller.sh" --release
                state_out=$("$util_scripts/system_state_configurer.sh" --set-default --core-only) || exit 1

            else

                # Output the message to the user and exit the script
                echo -e "Exiting the test, please resolve the system state configuration issue and try again."
                exit 1

            fi

        fi

        # Extract the TARGET_CPU_CORE value from the output
        TARGET_CPU_CORE=$(echo "$state_out" | awk -F'=' '/^TARGET_CPU_CORE=/{print $2; exit}')

        # Ensure that the TARGET_CPU_CORE value is a valid integer before using it in the speed tests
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
function setup_base_env() {
    # Function for setting up the global environment variables for the test suite. This includes determining the project's root 
    # directory, configuring paths for libraries, test data, and temporary files, and verifying system architecture and dependencies.

    # Determine the directory that the script is being executed from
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
    parsing_scripts="$root_dir/scripts/parsing_scripts"

    # Ensure that the CPU governor lock controller script is present if the system state is being configured
    if [ "$configure_sys_state" -eq 1 ]; then
        if [ ! -f "$util_scripts/cpu_governor_lock_controller.sh" ] || [ ! -r "$util_scripts/cpu_governor_lock_controller.sh" ]; then
            echo -e "[ERROR] - CPU governor lock controller script not found or not readable at $util_scripts/cpu_governor_lock_controller.sh, please check the project files and try again."
            exit 1
        fi
    fi

    # Declare the internal test script path variables
    result_parser_script="$parsing_scripts/parse_results.py"

    # Check if the system is ARM-based and if PMU checks are required
    if [[ "$(uname -m)" = arm* || "$(uname -m)" == aarch* ]]; then

        # Ensure that the system still has user access to the ARM PMU
        if ! lsmod | grep -q 'enable_ccr'; then
            echo -e "[WARNING] - ARM PMU access not enabled, attempting to resolve the issue..."
            sleep 2
            resolve_arm_pmu_access
        fi

    fi

    # Declare the global library directory path variables
    liboqs_path="$libs_dir/liboqs"

    # Ensure that the Liboqs library is present before proceeding
    if [ ! -d "$liboqs_path" ]; then
        echo "[ERROR] - Liboqs library not found in $libs_dir"
        exit 1
    fi

    # Declare the global test parameter variables
    machine_num=""
    number_of_runs=0

}

#-------------------------------------------------------------------------------------------------------------------------------
function set_result_paths() {
    # Helper function for setting the result storage paths based on the assigned machine-ID

    # Set the results directory paths based on the assigned machine-ID for these results
    machine_results_path="$test_data_dir/up_results/computational_performance/machine_$machine_num"
    parsed_results_path="$test_data_dir/results/computational_performance/machine_$machine_num"
    machine_speed_results="$machine_results_path/raw_speed_results"
    machine_mem_results="$machine_results_path/mem_results"
    kem_mem_results="$machine_mem_results/kem_mem_metrics"
    sig_mem_results="$machine_mem_results/sig_mem_metrics"

}

#-------------------------------------------------------------------------------------------------------------------------------
function get_machine_num() {
    # Helper function for getting the machine-ID from the user to assign to the test results

    # Declare the read exit status for the user prompts
    local exit_status

    # Prompt the user for the machine number to be assigned to the results
    while true; do

        # Get the machine-ID from the user
        read -p "What machine-ID would you like to assign to these results? - " user_response
        exit_status=$?

        # Ensure that the input was read in successfully
        if [ "$exit_status" -ne 0 ] && [ -z "$user_response" ]; then
            echo "[ERROR] - Unable to read the machine-ID. Exiting the test." >&2
            exit 1
        fi
        
        # Check that the input from the user is a valid integer and store it
        case "$user_response" in

            ''|*[!0-9]*)

                # Output to the user that the input is invalid
                echo -e "Invalid value, please enter a number.\n"
                continue
                ;;
            
            *)

                # Store the machine-ID  from the user and break out of the loop
                machine_num="$user_response"
                echo -e "\nMachine-ID set to $user_response\n"
                break
                ;;

        esac

    done

}

#-------------------------------------------------------------------------------------------------------------------------------
function handle_machine_id_clash() {
    # Helper function for handling the clash of pre-existing results for the machine-ID being already present when assigning
    # the machine-ID for the results. It prompts the user to either replace the old results or assign a new machine-ID.

    # Declare the read exit status for the user prompts
    local exit_status

    # Prompt the user for their choice until a valid response is given
    while true; do

        # Output the choices for handling the clash to the user
        echo -e "There are already results stored for Machine-ID ($machine_num), would you like to:"
        echo -e "1 - Replace old results and keep the same Machine-ID"
        echo -e "2 - Assign a different machine ID\n"

        # Read in the user's response
        read -p "Please select an option (1-2): " user_response
        exit_status=$?

        # Ensure that the input was read in successfully
        if [ "$exit_status" -ne 0 ] && [ -z "$user_response" ]; then
            echo "[ERROR] - Unable to read the Machine-ID clash option. Exiting the test." >&2
            exit 1
        fi

        # Determine the action based on the user's response
        case $user_response in

            1)
                # Remove old results and create new directories
                echo -e "\nReplacing old results\n"
                rm -rf "$machine_results_path"
                mkdir -p "$machine_speed_results" "$kem_mem_results" "$sig_mem_results"

                break
                ;;

            2)
                # Get a new machine-ID that will be assigned to the results instead
                echo -e "Assigning new Machine-ID for test results"
                get_machine_num

                # Set the results directory paths based on the newly assigned machine-ID
                set_result_paths

                # Ensure the new machine-ID does not have results already present
                if [ ! -d "$machine_results_path" ]; then
                    echo -e "No previous results present for Machine-ID ($machine_num), continuing test setup"
                    mkdir -p "$machine_speed_results" "$kem_mem_results" "$sig_mem_results"
                    break
                else
                    echo "There are previous results detected for the new Machine-ID value, please select a different value or replace the old results"
                fi
                ;;
        
        esac

    done

}

#-------------------------------------------------------------------------------------------------------------------------------
function get_test_options() {
    # Function for collecting testing parameters from the user. The function allows the user to assign a custom Machine-ID to 
    # the performance results or use the default ID. It prompts the user to specify the number of test runs required and 
    # validates the input to ensure correctness.

    # Declare the read exit status for the user prompts
    local exit_status

    # Ask the user if they wish to assign a custom Machine-ID to the performance results
    while true; do

        # Prompt the user for their response and read it in
        read -p "Do you wish to assign a custom Machine-ID to the performance results? [y/n] - " response_1
        exit_status=$?

        # Ensure that the input was read in successfully
        if [ "$exit_status" -ne 0 ] && [ -z "$response_1" ]; then
            echo "[ERROR] - Unable to read the custom Machine-ID response. Exiting the test." >&2
            exit 1
        fi

        # Determine what action to take based on the user's response
        case $response_1 in

            [Yy]* )

                # Get the machine-ID from the user to assign to the results
                get_machine_num
                break;;

            [Nn]* ) 

                # Output to the user that the default machine-ID will be used, and set it to 1
                echo -e "\nUsing default Machine-ID for saving results\n"
                machine_num="1"
                break;;

            * ) 

                # Output to the user that the input is invalid and prompt again
                echo -e "\nInvalid value, please answer (y/n)\n"
                ;;

        esac

    done

    # Ask the user for the number of test runs to perform
    while true; do

        # Prompt the user for their response and read it in
        read -p "Enter the number of test runs required: " user_run_num
        exit_status=$?

        # Ensure that the input was read in successfully
        if [ "$exit_status" -ne 0 ] && [ -z "$user_run_num" ]; then
            echo "[ERROR] - Unable to read the number of test runs. Exiting the test." >&2
            exit 1
        fi

        # Check if the input is a valid integer and store it if valid
        if [[ "$user_run_num" =~ ^[1-9][0-9]*$ ]]; then
            number_of_runs=$user_run_num
            echo -e "Number of test runs set to - $number_of_runs\n"
            break

        else
            echo -e "Invalid input. Please enter a valid integer above 0.\n"

        fi
    
    done

}

#-------------------------------------------------------------------------------------------------------------------------------
function setup_test_suite() {
    # Function for setting up the computational performance test suite. This includes creating the necessary directories 
    # for storing results, checking for existing results, creating the algorithms arrays, and setting up the filepaths for 
    # the test binaries.

    # Output the current task to the terminal
    echo "#########################"
    echo "Configure Test Parameters"
    echo -e "#########################\n"

    # Get the test parameters from the user and set the result directory paths
    get_test_options
    set_result_paths

    # Create the unparsed results directory for the machine-ID
    if [ -d "$test_data_dir/up_results" ]; then

        # Check if there are already results present for the assigned machine-ID and handle any clashes
        if [ -d "$machine_results_path" ]; then
            handle_machine_id_clash
        else
            mkdir -p "$machine_speed_results" "$kem_mem_results" "$sig_mem_results"
        fi

    else
        mkdir -p "$machine_speed_results" "$kem_mem_results" "$sig_mem_results"

    fi

    # Check if Parsed results already exist for the Machine-ID
    if [ -d "$parsed_results_path" ]; then

        # Output to the user that the parsed results already exist
        echo -e "[WARNING] - Parsed results already exist for Machine-ID ($machine_num)"
        get_user_yes_no "Would you like to replace the existing parsed results?"

        # Determine the next action based on the user's response
        if [ $user_y_n_response -eq 0 ]; then

            # Output to the user that the parsed results will not be replaced
            echo -e "[NOTICE] - Keeping existing parsed results, manual parsing is now required\n"
            sleep 2

            # Set the automatic result parsing flag to disabled
            parse_results=0

        elif [ $user_y_n_response -eq 1 ]; then

            # Output to the user that the parsed results will be replaced
            echo -e "[NOTICE] - Existing Parsed Results for Machine-ID ($machine_num) will be replaced\n"
            sleep 2

            # Set the flag to replace existing parsed results
            replace_old_results=1
            
        fi

    fi

    # Set the Liboqs test/bin directory path
    liboqs_test_path="$liboqs_path/build/tests"

    # Set the filepaths for the Liboqs speed test binaries
    kem_speed_bin="$liboqs_test_path/speed_kem"
    sig_speed_bin="$liboqs_test_path/speed_sig"

    # Set the filepaths for the Liboqs memory test binaries
    kem_mem_bin="$liboqs_test_path/test_kem_mem"
    sig_mem_bin="$liboqs_test_path/test_sig_mem"

    # Define the Liboqs test binaries to be checked
    test_bins=("$kem_speed_bin" "$sig_speed_bin" "$kem_mem_bin" "$sig_mem_bin")

    # Ensure the Liboqs binaries are present and executable
    for test_binary in "${test_bins[@]}"; do

        if [ ! -f "$test_binary" ]; then
            echo -e "\n[ERROR] - Liboqs test binaries - ($test_binary) not present, please verify build"
            exit 1
        elif [ ! -x "$test_binary" ]; then
            echo -e "\n[ERROR] - Liboqs test binaries - ($test_binary) not executable, please verify binary permissions"
            exit 1
        fi

    done

    # Set the alg-list txt filepaths
    kem_alg_file="$test_data_dir/alg_lists/kem_algs.txt"
    sig_alg_file="$test_data_dir/alg_lists/sig_algs.txt"

    # Create the PQC KEM and digital signature algorithm list arrays
    kem_algs=()
    while IFS= read -r line; do
        kem_algs+=("$line")
    done < $kem_alg_file

    sig_algs=()
    while IFS= read -r line; do
        sig_algs+=("$line")
    done < $sig_alg_file

    # Declare the PQC algorithm cryptographic operations arrays
    op_kem=("Keygen" "Encaps" "Decaps")
    op_sig=("Keygen" "Sign" "Verify")

}

#-------------------------------------------------------------------------------------------------------------------------------
function check_test_exit_status() {
    # Helper function for checking the exit status of the performance testing binaries

    # Store the passed exit code and test type
    local exit_code="$1"
    local test_type="$2"

    # If the testing failed, output error and exit script
    if [ "$exit_code" -ne 0 ]; then
        echo -e "\n[ERROR] - The $test_type performance testing failed"
        exit 1
    fi

}

#-------------------------------------------------------------------------------------------------------------------------------
function speed_tests() {
    # Function for performing the PQC CPU speed benchmarking tests via Liboqs. This includes running the KEM and digital 
    # signature speed tests for the specified number of runs and storing the results in the appropriate results directories.

    # Output the current task to the terminal
    echo "##############################"
    echo "Performing PQC CPU Speed Tests"
    echo -e "##############################\n"

    # Apply the selected CPU core to the Liboqs speed binaries when system state configuration is enabled
    local cpu_affinity=()
    if [ "$configure_sys_state" -eq 1 ]; then
        cpu_affinity=(taskset -c "$TARGET_CPU_CORE")
    fi

    # Perform the Liboqs CPU performance testing for the specified number of runs
    for run_num in $(seq 1 $number_of_runs); do 

        # Execute the KEM CPU performance benchmarking based on system state configuration
        echo -e "Performing PQC KEM speed test run number - $run_num\n"
        "${cpu_affinity[@]}" "$kem_speed_bin" > "$machine_speed_results/test_kem_speed_$run_num.csv"
        exit_status=$?
        check_test_exit_status $exit_status "KEM Speed"

        # Execute digital signature CPU performance benchmarking
        echo -e "Performing PQC digital signature speed test run number - $run_num\n"
        "${cpu_affinity[@]}" "$sig_speed_bin" > "$machine_speed_results/test_sig_speed_$run_num.csv"
        exit_status=$?
        check_test_exit_status $exit_status "SIG Speed"

    done

}

#-------------------------------------------------------------------------------------------------------------------------------
function mem_tests() {
    # Function for performing PQC memory benchmarking tests using Liboqs. Runs KEM and digital signature memory tests 
    # for the specified number of runs, collecting memory usage metrics for each cryptographic operation and saving
    # the results in the appropriate directories.

    # Output the current task to the terminal
    echo -e "###########################"
    echo -e "Performing PQC Memory Tests"
    echo -e "###########################\n"

    # Create a temporary directory for this test's Valgrind output and intermediate files
    mkdir -p "$tmp_dir"
    mem_tmp_dir=$(mktemp -d "$tmp_dir/mem_test_tmp.XXXXXX")
    exit_status=$?

    # Ensure that the temporary memory test directory was created successfully
    if [ $exit_status -ne 0 ]; then
        echo "[ERROR] - Failed to create the temporary memory test directory." >&2
        exit 1
    fi

    # Clean up this test's temporary files when the memory tests exit
    trap 'rm -rf -- "$mem_tmp_dir"' EXIT
    trap 'exit 130' INT TERM

    # Run the memory test binaries from this directory so their temporary files stay with this test
    cd "$mem_tmp_dir"
    exit_status=$?

    # Ensure that the script was able to change to the temporary memory test directory successfully
    if [ $exit_status -ne 0 ]; then
        echo "[ERROR] - Failed to change to the temporary memory test directory." >&2
        exit 1
    fi

    # Perform the Liboqs memory performance testing for the specified number of runs
    for run_count in $(seq 1 $number_of_runs); do

        # Output the current test run number to the terminal
        echo -e "Memory Test Run - $run_count\n\n"
        
        # Output the current set of tests to the terminal
        echo -e "KEM Memory Tests\n"

        # Loop through the KEM algorithms and perform the memory tests
        for kem_alg in "${kem_algs[@]}"; do

            # Perform the memory metrics test for each cryptographic operation
            for operation in {0..2}; do

                # Get the current operation string and output to the terminal
                op_kem_str=${op_kem[operation]}
                echo -e "$kem_alg - $op_kem_str Test\n"

                # Run the memory test with the Valgrind memory profiler and output the memory metrics
                filename="$kem_mem_results/${kem_alg}_${operation}_${run_count}.txt"
                valgrind --tool=massif --stacks=yes --massif-out-file="$mem_tmp_dir/massif.out" "$kem_mem_bin" "$kem_alg" "$operation"
                exit_status=$?
                check_test_exit_status $exit_status "KEM Memory"

                # Convert the Valgrind massif output to a human-readable format and save it to the results file
                ms_print "$mem_tmp_dir/massif.out" > "$filename"
                exit_status=$?
                check_test_exit_status $exit_status "KEM Memory Massif Conversion"

                # Remove the temporary Valgrind massif output file to clean up before the next test
                rm -f "$mem_tmp_dir/massif.out"
                echo -e "\n"
  
            done

            # Clear the temp memory results directory before the next test
            rm -rf "$mem_tmp_dir/tmp/"

        done

        # Output the current set of tests to the terminal
        echo -e "\nDigital Signature Memory Tests\n"

        # Loop through the digital signature algorithms and perform memory tests
        for sig_alg in "${sig_algs[@]}"; do

            # Perform the memory metrics test for each cryptographic operation
            for operation in {0..2}; do

                # Get the current operation string and output to the terminal
                op_sig_str=${op_sig[operation]}
                echo -e "$sig_alg - $op_sig_str Test\n"

                # Run the memory test with the Valgrind memory profiler and output the memory metrics
                filename="$sig_mem_results/${sig_alg}_${operation}_${run_count}.txt"
                valgrind --tool=massif --stacks=yes --massif-out-file="$mem_tmp_dir/massif.out" "$sig_mem_bin" "$sig_alg" "$operation"
                exit_status=$?
                check_test_exit_status $exit_status "SIG Memory"

                # Convert the Valgrind massif output to a human-readable format and save it to the results file
                ms_print "$mem_tmp_dir/massif.out" > "$filename"
                exit_status=$?
                check_test_exit_status $exit_status "SIG Memory Massif Conversion"

                # Remove the temporary Valgrind massif output file to clean up before the next test
                rm -f "$mem_tmp_dir/massif.out"
                echo -e "\n"

            done

            # Clear the temp memory results directory before the next test
            rm -rf "$mem_tmp_dir/tmp/"

        done

    done

}

#-------------------------------------------------------------------------------------------------------------------------------
function handle_result_parsing() {
    # Function for handling automatic result parsing based on user-defined flags. This function determines whether to parse 
    # results automatically, replace old results, or skip parsing based on the flags set during the test setup. It calls the 
    # parsing script with the appropriate arguments and verifies the success of the parsing process.

    # Check if the automatic result parsing flag is set to enabled
    if [ $parse_results -eq 1 ]; then

        # Call the automatic parsing script based on whether old results need to be replaced
        if [ $replace_old_results -eq 0 ]; then

            # Call the result parsing script to parse the results with the replace flag not set
            python3 "$result_parser_script" \
                --parse-mode="computational"  \
                --machine-id="$machine_num" \
                --total-runs=$number_of_runs
            exit_status=$?

        else

            # Call the result parsing script to parse the results with the replace flag set
            python3 "$result_parser_script" \
                --parse-mode="computational"  \
                --machine-id="$machine_num" \
                --total-runs=$number_of_runs \
                --replace-old-results
            exit_status=$?

        fi

        # Ensure that the parsing script completed successfully
        if [ $exit_status -ne 0 ]; then
            echo -e "\n[WARNING] - Result parsing failed, manual calling of parsing script is now required\n"
        fi

    elif [ $parse_results -eq 0 ]; then

        # Output the complete message with the test results path to the user
        echo -e "All performance testing complete, the unparsed results for Machine-ID ($machine_num) can be found in:"
        echo "$machine_results_path"
        
    else
        echo -e "\n[ERROR] - parse_results flag not set correctly, manual calling of parsing script is now required\n"
        exit 1
            
    fi

}

#-------------------------------------------------------------------------------------------------------------------------------
function main() {
    # Main function for controlling the automated PQC computational performance testing using the Liboqs library.

    # Output the welcome message to the terminal
    echo "#################################################"
    echo "PQC-LEO - Computational Performance Testing Suite"
    echo -e "#################################################\n"

    # Set the default automatic result parsing flags
    parse_results=1
    replace_old_results=0

    # Set the global flags for configuring system state
    configure_sys_state=0
    use_custom_sys_state=0
    sys_state_configure_flag="--set-default"
    CPU_GOVERNOR_BACKUP_OWNER=""
    cpu_governor_lock_held=0
    trap_cleanup_done=0

    # Parse the command line arguments passed to the script, if any
    if [[ $# -gt 0 ]]; then
        parse_args "$@"
    fi

    # Setup the base environment and testing suite setup
    setup_base_env
    setup_test_suite

    # Configure the system state if the user has chosen to do so before starting the performance tests
    if [ "$configure_sys_state" -eq 1 ]; then
        sys_state_configure "test_start"

        # Output the CPU core and its current governor for the speed tests to the user
        local current_cpu_governor
        current_cpu_governor=$(cat "/sys/devices/system/cpu/cpu$((10#$TARGET_CPU_CORE))/cpufreq/scaling_governor" 2>/dev/null)
        echo -e "\n[NOTICE] - Using CPU core $TARGET_CPU_CORE with CPU governor ${current_cpu_governor:-unknown} for the speed tests\n"

    fi

    # Perform the Liboqs speed tests
    speed_tests

    # Run the memory tests in a subshell so their working directory and cleanup traps stay local to the memory tests
    local mem_tmp_dir
    (mem_tests)
    exit_status=$?

    # Ensure that the memory tests completed successfully, if not exit the script
    if [ $exit_status -ne 0 ]; then
        exit "$exit_status"
    fi

    # Output the testing complete message to the user
    echo -e "All performance testing complete"

    # Handle the automatic result parsing based on the user input flags
    handle_result_parsing

}
main "$@"
