#!/bin/bash

# Copyright (c) 2023-2026 Callum Turino
# SPDX-License-Identifier: MIT

# Utility script for cleaning up project files produced during PQC benchmarking.
# Provides options to uninstall computational performance libraries, clear old benchmarking results, 
# and generated TLS keys, or perform both actions. Uninstalling will remove the necessary libraries and 
# installations from the system. Clearing results will remove test outputs and key material under the 
# test-data directory.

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
            echo "[ERROR] - Unable to read a response." >&2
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
function setup_base_env() {
    # Function for initialising the global environment variables required by the utility script. This involves identifying the 
    # project's root directory and setting up paths for libraries, test data, temporary files, and other resources.

    # Determine the directory that the script is being executed from
    script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

    # Try and find the .pqc_leo_dir_marker.tmp file to determine the project's root directory
    current_dir="$script_dir"

    # Continue moving up the directory tree until the .pqc_leo_dir_marker.tmp file is found
    while true; do

        # Check if the .pqc_leo_dir_marker.tmp file is present
        if [ -f "$current_dir/.pqc_leo_dir_marker.tmp" ]; then
            root_dir="$current_dir"  # Set root_dir to the directory, not including the file name
            break
        fi

        # Move up a directory and store the new path
        current_dir=$(dirname "$current_dir")

        # If the system's root directory is reached and the file is not found, exit the script
        if [ "$current_dir" == "/" ]; then
            echo -e "[ERROR] - Root directory path file not present, please ensure the path is correct and try again."
            echo "If the project has not been set up, the cleaner script can not be used"
            exit 1
        fi

    done

    # Declare the main directory path variables based on the project's root dir
    dependency_dir="$root_dir/dependency_libs"
    libs_dir="$root_dir/lib"
    tmp_dir="$root_dir/tmp"
    test_data_dir="$root_dir/test_data"
    test_scripts_dir="$root_dir/scripts/test_scripts"
    parsing_scripts_dir="$root_dir/scripts/parsing_scripts"

    # Declare the global library directory path variables
    openssl_path="$libs_dir/openssl_4.0.3"
    liboqs_path="$libs_dir/liboqs"
    oqs_provider_path="$libs_dir/oqs_provider"

    # Declaring the global source-code directory path variables
    liboqs_source="$tmp_dir/liboqs_source"
    oqs_provider_source="$tmp_dir/oqs_provider_source"
    openssl_source="$tmp_dir/openssl_4.0.3"

    # Declaring the global test-data directory path variables
    test_data_results="$test_data_dir/results"
    test_data_up_results="$test_data_dir/up_results"
    test_data_keys="$test_data_dir/keys"
    test_data_alg_lists_dir="$test_data_dir/alg_lists"

    # Declaring the __pycache__ locations array
    pycache_locations=("$test_scripts_dir/__pycache__" "$parsing_scripts_dir/__pycache__" "$parsing_scripts_dir/internal_scripts/__pycache__")

}

#-------------------------------------------------------------------------------------------------------------------------------
function select_uninstall_mode() {
    # Function for selecting the uninstall option for the currently installed dependency libraries. The function will also 
    # remove the generated algorithms lists from the test-data directory depending on the user's uninstall choice. Additionally, 
    # it will remove the __pycache__ directories that may be generated by the parsing scripts to ensure a fully clean environment.

    # Declare the read exit status for the user prompts
    local exit_status

    # Output the current task to the terminal
    echo -e "\n########################"
    echo "Uninstalling Libraries"
    echo -e "########################"

    # Prompt the user for their choice until a valid response is given
    while true; do

        # Output the choices for uninstalling the libraries
        echo -e "\nPlease Select one of the following uninstall options"
        echo "1 - Uninstall Liboqs Library Only"
        echo "2 - Uninstall OQS-Provider Library only"
        echo "3 - Uninstall OpenSSL 4.0.3 Only"
        echo "4 - Uninstall all Libraries"
        echo "5 - Exit Setup"

        # Read in the user's response
        read -p "Enter your choice (1-5): " user_opt
        exit_status=$?

        # Ensure that the input was read in successfully
        if [ "$exit_status" -ne 0 ] && [ -z "$user_opt" ]; then
            echo "[ERROR] - Unable to read the uninstall option." >&2
            exit 1
        fi

        # Determine the action based on the user's response
        case "$user_opt" in 

            1)
                # Uninstall Liboqs only
                rm -rf "$liboqs_path"
                rm "$test_data_alg_lists_dir/kem_algs.txt"
                rm "$test_data_alg_lists_dir/sig_algs.txt"
                echo -e "\nLiboqs Uninstalled"
                break;;
            
            2)
                # Uninstall OQS-Provider only
                rm -rf "$oqs_provider_path"
                rm $test_data_alg_lists_dir/*tls*.txt
                echo -e "\nOQS-Provider Uninstalled"
                break;;

            3)
                # Uninstall OpenSSL 4.0.3 only
                rm -rf "$openssl_path"
                echo -e "\nOpenSSL 4.0.3 Uninstalled"
                break;;

            4)
                # Uninstall all dependency libraries
                rm -rf "$libs_dir" && rm -rf "$tmp_dir" && rm -rf "$dependency_dir"
                rm -rf "$root_dir/.pqc_leo_dir_marker.tmp"
                rm -rf "$test_data_alg_lists_dir"
                echo -e "\nAll Libraries Uninstalled"
                break;;

            5)
                # Exit the script
                echo "Exiting Uninstall Script!"
                exit 0
                ;;

            *)
                # Output to the user that the input is invalid and prompt again
                echo -e "\nInvalid option, please select a valid option value (1-5)\n"
                ;;
            
        esac

    done

    # Ask the user if they want to remove __pycache__ directories for parsing scripts
    echo -e "\nPycache Removal:"
    get_user_yes_no "Do you also want to remove __pycache__ directories generated from the parsing scripts?"

    # Determine the user's response and act accordingly
    if [ "$user_y_n_response" -eq 1 ]; then

        # Output the current task to the terminal
        echo -e "Removing Parsing Scripts __pycache__ Directories..."

        # Loop through the pycache locations and remove them if they exist
        for pycache_location in "${pycache_locations[@]}"; do
            if [ -d "$pycache_location" ]; then
                echo -e "\nRemoving parsing scripts pycache directory: $pycache_location"
                rm -rf "$pycache_location"
                echo -e "Parsing scripts pycache directory removed\n"
            fi
        done

    else
        echo "Skipping removal of parsing scripts __pycache__ directories."

    fi

}

#-------------------------------------------------------------------------------------------------------------------------------
function remove_old_results() {
    # Function for removing old test results and generated keys directories from the test-data directory

    # Declare the read exit status for the user prompts
    local exit_status

    # Output the current task to the terminal
    echo -e "\n###############################"
    echo "Clearing Results and TLS Keys"
    echo -e "###############################\n"

    # Verify the user definitely wants to remove all results and keys
    while true; do 

        # Prompt the user for confirmation to remove all results and keys
        read -p "Are you sure you want to remove all stored results and generated keys? This cannot be reversed if you do not have backup copies! (y/n): " user_input
        exit_status=$?

        # Ensure that the input was read in successfully
        if [ "$exit_status" -ne 0 ] && [ -z "$user_input" ]; then
            echo "[ERROR] - Unable to read the confirmation response." >&2
            exit 1
        fi

        # Check if the user wants to remove all results and keys
        if [ "$user_input" == "y" ]; then
            break
        elif [ "$user_input" == "n" ]; then
            echo "Exiting Cleaning Script!"
            exit 1
        else
            echo -e "\nInvalid input, please enter 'y' or 'n'\n"
        fi

    done

    # Remove all relevant directories
    rm -rf "$test_data_results"
    rm -rf "$test_data_up_results"
    rm -rf "$test_data_keys"
    echo -e "\nAll results and generated keys cleared\n"

}

#-------------------------------------------------------------------------------------------------------------------------------
function main() {
    # Main function for controlling the uninstall utility script

    # Declare the read exit status for the user prompts
    local exit_status

    # Setup the base environment for the utility script
    setup_base_env
    
    # Output the welcome message to the terminal
    echo "#################################"
    echo "Project Cleaner Utility Script"
    echo "#################################"

    # Determine what clearing action the user would like to perform
    while true; do

        # Output the uninstall options to the user
        echo -e "\nPlease select what clearing action you would like to perform"
        echo "1 - Uninstall Libraries Only"
        echo "2 - Clear old test results and generated TLS Keys Only"
        echo "3 - Uninstall libraries and clear old test results/generated TLS keys"
        echo "4 - Exit Cleaning Script"

        # Read in the user's response
        read -p "Enter your choice (1-4): " user_opt
        exit_status=$?

        # Ensure that the input was read in successfully
        if [ "$exit_status" -ne 0 ] && [ -z "$user_opt" ]; then
            echo "[ERROR] - Unable to read the selected option." >&2
            exit 1
        fi

        # Determine the action based on the user's response
        case "$user_opt" in 

            1)
                # Uninstall dependency libraries only
                echo -e "\nOption 1 Selected: Uninstall Libraries Only"
                select_uninstall_mode
                break;;

            2)
                # Clear old test results and generated keys only
                echo -e "\nOption 2 Selected: Clear Old Test Results and Generated TLS Keys"
                remove_old_results
                break;;

            3)
                # Uninstall both OQS libraries and clear old test results and generated keys
                echo -e "\nOption 3 Selected: Uninstall Libraries and Clear Old Test Results/Generated TLS Keys"
                select_uninstall_mode
                remove_old_results
                break;;

            4)
                # Exit the script
                echo "Exiting Uninstall Script!"
                exit 1
                ;;

            *)
                # Output to the user that the input is invalid and prompt again
                echo -e "\nInvalid option, please select a valid option value (1-4)\n"
                ;;
            
        esac
    
    done
    
}
main
