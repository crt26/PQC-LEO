"""
Copyright (c) 2023-2026 Callum Turino
SPDX-License-Identifier: MIT

Result aggregation module for PQC-LEO benchmarking tools. Defines classes for calculating averages from multi-run
computational and TLS performance results and for condensing energy readings. This module is used internally by the
main parsing scripts and is not intended to be run standalone. It handles memory, computational speed, TLS handshake,
TLS speed, and energy result data and exports the aggregated values in structured CSV format.
"""

#------------------------------------------------------------------------------------------------------------------------------
import pandas as pd
import os
import numpy as np
import sys

#------------------------------------------------------------------------------------------------------------------------------
class ComputationalAverager:

    #------------------------------------------------------------------------------
    def __init__(self, dir_paths, kem_algs, sig_algs, num_runs, alg_operations):
        """ Class for generating average metrics from computational performance results.
            Computes per-algorithm averages across multiple benchmarking runs for both 
            memory usage and CPU speed results. Called by the computational performance 
            parsing script after results have been processed into structured CSVs. """

        # Set the global class variables used in the class methods
        self.dir_paths = dir_paths
        self.num_runs = num_runs
        self.kem_algs = kem_algs
        self.sig_algs = sig_algs
        self.alg_operations = alg_operations

    #------------------------------------------------------------------------------
    def avg_mem(self):
        """ Method for taking in the provided memory results and generating an average 
            for all the runs for the machine-ID included in the results paths """

        # Declare the filepath prefix variables
        kem_mem_file_prefix = os.path.join(self.dir_paths['type_mem_dir'], "kem_mem_metrics_")
        sig_mem_file_prefix = os.path.join(self.dir_paths['type_mem_dir'], "sig_mem_metrics_")

        # Declare the dataframes and fieldnames
        mem_fieldnames = ["Algorithm", "Operation", "instructions", "peakBytes", "Heap", "extHeap", "Stack"]
        kem_mem_avg = pd.DataFrame(columns=mem_fieldnames)
        sig_mem_avg = pd.DataFrame(columns=mem_fieldnames)

        """ Calculate KEM Memory Averages """
        # Loop through the KEM algorithms
        for kem_alg in self.kem_algs:

            # Create the combined operations dataframe for the current algorithm
            combined_operations = pd.DataFrame(columns=mem_fieldnames)

            # Loop through the results files for the number of test runs
            for run_count in range(1, self.num_runs+1):

                # Set the filename and read the csv into dataframe
                kem_mem_filename = kem_mem_file_prefix + str(run_count) + ".csv"
                temp_df = pd.read_csv(kem_mem_filename)

                # Get the operations for the current algorithm across all files into one
                if run_count == 1:
                    combined_operations = temp_df.loc[temp_df["Algorithm"] == kem_alg]
                else:
                    temp_df = temp_df.loc[temp_df["Algorithm"] == kem_alg]
                    combined_operations = pd.concat([temp_df, combined_operations], ignore_index=True, sort=False)
            
            # Get the averages for each KEM cryptographic operation
            for operation in self.alg_operations['kem_operations']:
                
                # Get a list of the cryptographic operation metric averages 
                operation_average = combined_operations.loc[combined_operations["Operation"].str.contains(operation)]
                operation_average = operation_average[mem_fieldnames[2:]]

                # Calculate the averages for the KEM results
                operation_average = (operation_average.mean(axis=0)).to_frame()
                            
                # Create a new row and export to the main KEM memory average dataframe
                row = operation_average.iloc[:, 0].to_list()
                row.insert(0, kem_alg)
                row.insert(1, operation)
                kem_mem_avg.loc[len(kem_mem_avg)] = row

        """ Calculate the Digital Signature Memory Averages """
        # Loop through the digital signature algorithms
        for sig_alg in self.sig_algs:

            # Create the combined cryptographic operations dataframe for the current algorithm
            combined_operations = pd.DataFrame(columns=mem_fieldnames)

            # Loop through the run files
            for run_count in range(1, self.num_runs+1):

                # Set the filename and read the csv into dataframe
                sig_mem_filename = sig_mem_file_prefix + str(run_count) + ".csv"
                temp_df = pd.read_csv(sig_mem_filename)

                # Get the cryptographic operations for the current algorithm across all files into one
                if run_count == 1:
                    combined_operations = temp_df.loc[temp_df["Algorithm"] == sig_alg]
                else:
                    temp_df = temp_df.loc[temp_df["Algorithm"] == sig_alg]
                    combined_operations = pd.concat([temp_df, combined_operations], ignore_index=True, sort=False)

            # Get the averages for each signature cryptographic operation
            for operation in self.alg_operations['sig_operations']:

                # Create a list of the operation metric averages
                operation_average = combined_operations.loc[combined_operations["Operation"].str.contains(operation, regex=False)]
                operation_average = operation_average[mem_fieldnames[2:]]

                # Calculate the averages
                operation_average = (operation_average.mean(axis=0)).to_frame()

                # Create a new row and export to the main digital signature memory average dataframe
                row = operation_average.iloc[:, 0].to_list()
                row.insert(0, sig_alg)
                row.insert(1, operation)
                sig_mem_avg.loc[len(sig_mem_avg)] = row

        # Export the average csv files
        kem_csv_name = os.path.join(self.dir_paths['type_mem_dir'], "kem_mem_avg.csv")
        kem_mem_avg.to_csv(kem_csv_name, index=False)
        sig_csv_name = os.path.join(self.dir_paths['type_mem_dir'], "sig_mem_avg.csv")
        sig_mem_avg.to_csv(sig_csv_name, index=False)

    #------------------------------------------------------------------------------
    def avg_speed(self):
        """ Method for taking in the provided speed results and generating an average 
            for all the runs for the machine-ID included in the results paths """

        # Declare the filepath prefix variables and fieldnames list
        kem_filename_prefix = os.path.join(self.dir_paths['type_speed_dir'], "test_kem_speed_")
        sig_filename_prefix = os.path.join(self.dir_paths['type_speed_dir'], "test_sig_speed_")
        speed_fieldnames = []

        # Get the fieldnames from the first file
        test_filename = "test_kem_speed_1.csv"
        test_filename = os.path.join(self.dir_paths['type_speed_dir'], test_filename)

        # Load the test file into a dataframe and put the headers into a list
        check_df = pd.read_csv(test_filename)
        speed_fieldnames = check_df.columns.to_list()

        # Set the output dataframe headers
        kem_speed_avg = pd.DataFrame(columns=speed_fieldnames)
        sig_speed_avg = pd.DataFrame(columns=speed_fieldnames)

        """ Calculate the KEM Speed Averages """
        # Loop through the KEM algorithms
        for kem_alg in self.kem_algs:

            # Create the combined averages dataframe
            combined_operations = pd.DataFrame(columns=speed_fieldnames)

            # Loop through the run files
            for run_count in range(1, self.num_runs+1):

                # Set the filename and read the csv into dataframe
                kem_filename = kem_filename_prefix + str(run_count) + ".csv"
                temp_df = pd.read_csv(kem_filename)

                # Get the algorithm cryptographic operations across all files into one
                if run_count == 1:
                    combined_operations = temp_df.loc[temp_df["Algorithm"] == kem_alg]
                else:
                    temp_df = temp_df.loc[temp_df["Algorithm"] == kem_alg]
                    combined_operations = pd.concat([temp_df, combined_operations], ignore_index=True, sort=False)

            # Get the average for each cryptographic operation
            for operation in self.alg_operations['kem_operations']:

                # Create a list of cryptographic operation metric averages
                operation_average = combined_operations.loc[combined_operations["Operation"].str.contains(operation, regex=False)]
                operation_average = operation_average[speed_fieldnames[2:]]

                # Calculate the average for the cryptographic operation
                operation_average = (operation_average.mean(axis=0)).to_frame()

                # Create a new row and export to the main KEM speed average dataframe
                row = operation_average.iloc[:, 0].to_list()
                row.insert(0, kem_alg)
                row.insert(1, operation)
                kem_speed_avg.loc[len(kem_speed_avg)] = row

        """ Calculate the Digital Signature Speed Averages """
        # Loop through the digital signature algorithms
        for sig_alg in self.sig_algs:

            # Create the combined averages dataframe
            combined_operations = pd.DataFrame(columns=speed_fieldnames)

            # Loop through the run files
            for run_count in range(1, self.num_runs+1):

                # Set the filename and read the csv into dataframe
                sig_filename = sig_filename_prefix + str(run_count) + ".csv"
                temp_df = pd.read_csv(sig_filename)

                # Get the algorithm cryptographic operations across all files into one
                if run_count == 1:
                    combined_operations = temp_df.loc[temp_df["Algorithm"] == sig_alg]
                else:
                    temp_df = temp_df.loc[temp_df["Algorithm"] == sig_alg]
                    combined_operations = pd.concat([temp_df, combined_operations], ignore_index=True, sort=False)
            
            # Get the average for each cryptographic operation
            for operation in self.alg_operations['sig_operations']:

                # Create a list of cryptographic operation metric averages
                operation_average = combined_operations.loc[combined_operations["Operation"].str.contains(operation, regex=False)]
                operation_average = operation_average[speed_fieldnames[2:]]

                # Calculate the average for the cryptographic operation
                operation_average = (operation_average.mean(axis=0)).to_frame()

                # Create a new row and export to the main digital signature speed average dataframe
                row = operation_average.iloc[:, 0].to_list()
                row.insert(0, sig_alg)
                row.insert(1, operation)
                sig_speed_avg.loc[len(sig_speed_avg)] = row

        # Export the average csv files
        kem_csv_name = os.path.join(self.dir_paths['type_speed_dir'], "kem_speed_avg.csv")
        kem_speed_avg.to_csv(kem_csv_name, index=False)
        sig_csv_name = os.path.join(self.dir_paths['type_speed_dir'], "sig_speed_avg.csv")
        sig_speed_avg.to_csv(sig_csv_name, index=False)

#------------------------------------------------------------------------------------------------------------------------------
class TLSAverager:

    #------------------------------------------------------------------------------
    def __init__(self, dir_paths, num_runs, algs_dict, pqc_type_vars, col_headers):
        """ Class for generating average metrics from TLS benchmarking results.
            Supports PQC, Hybrid-PQC, and classical handshake results, as well as OpenSSL
            speed tests. Computes per-algorithm averages across multiple runs and outputs 
            them to CSV format. Called by the TLS performance parsing script. """
        
        # Set the global class variables used in the class methods
        self.dir_paths = dir_paths
        self.num_runs = num_runs
        self.algs_dict = algs_dict
        self.pqc_type_vars = pqc_type_vars
        self.col_headers = col_headers

    #------------------------------------------------------------------------------
    def gen_pqc_avgs(self):
        """ Method for taking in the provided PQC TLS handshake results and 
            generating an average for all the runs for the machine-ID included in 
            the results paths """
               
        # Process the result averages for both PQC (0) and PQC-Hybrid (1) TLS test types
        for type_index in range (0,2):

            # Define the base average dataframe used to store all the signature/KEM averages for the current test type
            base_avg_df = pd.DataFrame(columns=self.col_headers['pqc_based_avg_headers'])

            # Loop through each signing algorithm
            for sig in self.algs_dict[self.pqc_type_vars["sig_alg_type"][type_index]]:

                # Get the current signing algorithm from sig_path
                sig_path = os.path.join(self.dir_paths[self.pqc_type_vars['results_type'][type_index]], sig)

                # Create the dataframe and filepaths
                sig_avg_df = pd.DataFrame(columns=self.col_headers['pqc_based_avg_headers'])
                
                # Get the sig/kem averages by reading in the average for a specific kem across all runs
                for kem in self.algs_dict[self.pqc_type_vars["kem_alg_type"][type_index]]:

                    # Set runs used to default to the total number of runs
                    first_runs_used = self.num_runs
                    reused_runs_used = self.num_runs

                    # Reset the combined sig dataframe
                    sig_first_combined_df = pd.DataFrame(columns=self.col_headers['pqc_based_headers'])
                    sig_reused_combined_df = pd.DataFrame(columns=self.col_headers['pqc_based_headers'])

                    # Loop through the runs
                    for current_run in range(1, self.num_runs+1):

                        # Set the current run filepath
                        current_run_filename = f"tls_handshake_{sig}_run_{current_run}.csv"
                        current_run_filepath = os.path.join(sig_path, current_run_filename)

                        # Read in the current run CSV to get metrics
                        current_run_df = pd.read_csv(current_run_filepath)

                        # Extract the data for the current KEM
                        kem_df = current_run_df[current_run_df["KEM Algorithm"] == kem]

                        # Separate the data into combined dataframes
                        if current_run == 1:
                            sig_first_combined_df = kem_df.iloc[0:1]
                            sig_reused_combined_df = kem_df.iloc[1:2]
                        else:
                            sig_first_combined_df = pd.concat([sig_first_combined_df, kem_df.iloc[0:1]])
                            sig_reused_combined_df = pd.concat([sig_reused_combined_df, kem_df.iloc[1:2]])
    
                        # Define the average rows
                        sig_first_average_row = [sig, kem, ""]
                        sig_reused_average_row = [sig, kem, "*"]
                    
                    # Remove any runs that contain an inf value for the current sig/kem combo
                    valid_sig_first_combined_df = sig_first_combined_df[~sig_first_combined_df.isin([np.inf, -np.inf]).any(axis=1)]
                    valid_sig_reused_combined_df = sig_reused_combined_df[~sig_reused_combined_df.isin([np.inf, -np.inf]).any(axis=1)]

                    # Calculate the number of runs used in the average for the current sig/kem combo
                    first_runs_used = len(valid_sig_first_combined_df)
                    reused_runs_used = len(valid_sig_reused_combined_df)

                    # Get the average value for each column and append to new row var
                    for column in self.col_headers['pqc_based_headers']:

                        # Check if the current column is one that should be averaged
                        if column in self.col_headers['pqc_based_headers'][:3]:
                            continue

                        else:

                            # Handle instances where there are no valid runs for the current sig/kem combo
                            if valid_sig_first_combined_df.empty:
                                sig_first_average_row.append("N/A")
                            else:
                                sig_first_average_row.append(float(valid_sig_first_combined_df[column].mean()))

                            if valid_sig_reused_combined_df.empty:
                                sig_reused_average_row.append("N/A")
                            else:
                                sig_reused_average_row.append(float(valid_sig_reused_combined_df[column].mean()))

                    # Add the total runs and runs used in average to the end of the average rows
                    sig_first_average_row.append(first_runs_used)
                    sig_first_average_row.append(self.num_runs)
                    sig_reused_average_row.append(reused_runs_used)
                    sig_reused_average_row.append(self.num_runs)

                    # Append the average rows onto the averages dataframe
                    sig_avg_df.loc[len(sig_avg_df)] = sig_first_average_row
                    sig_avg_df.loc[len(sig_avg_df)] = sig_reused_average_row

                # Append the current signing algorithm averages to the base average dataframe for the current test type
                if base_avg_df.empty:
                    base_avg_df = sig_avg_df.copy()
                else:
                    base_avg_df = pd.concat([base_avg_df, sig_avg_df], ignore_index=True, sort=False)

                # Output the averages for the current signing algorithm to csv file
                avg_out_filename = f"tls_handshake_{sig}_avg.csv"
                avg_out_filepath = os.path.join(sig_path, avg_out_filename)
                sig_avg_df.to_csv(avg_out_filepath, index=False)

            # Output the base averages for the current test type to csv file
            base_avg_filename = f"{self.pqc_type_vars['type_prefix'][type_index]}_base_results_avg.csv"
            base_avg_filepath = os.path.join(self.dir_paths[self.pqc_type_vars["base_type"][type_index]], base_avg_filename)
            base_avg_df.to_csv(base_avg_filepath, index=False)

    #------------------------------------------------------------------------------
    def gen_classic_avgs(self):
        """ Method for taking in the provided classic TLS handshake results and 
            generating an average for all the runs for the machine-ID included in 
            the results paths"""

        # Declaring main average dataframe
        classic_avg_df = pd.DataFrame(columns=self.col_headers['classic_avg_headers'])

        # Loop through each classic signing algorithm to process the result files
        for classic_sig in self.algs_dict["classic_sig_algs"]:
    
            # Loop through each key exchange group and ciphersuite combo for the current signing algorithm
            for key_exchange_group in self.algs_dict["classic_key_exchange_groups"]:
                for ciphersuite in self.algs_dict["ciphersuites"]:

                    # Reset the combined dataframes for the current combination
                    first_use_combined_df = pd.DataFrame(columns=self.col_headers['classic_headers'])
                    reused_combined_df = pd.DataFrame(columns=self.col_headers['classic_headers'])

                    # Loop through all runs
                    for current_run in range(1, self.num_runs+1):

                        # Set the current run filepath
                        current_run_filename = f"classic_results_run_{str(current_run)}.csv"
                        current_run_filepath = os.path.join(self.dir_paths['classic_handshake_results'], current_run_filename)

                        # Read the current run CSV and extract the current combination
                        current_run_df = pd.read_csv(current_run_filepath)
                        combination_df = current_run_df[
                            (current_run_df["Signing Algorithm"] == classic_sig) & 
                            (current_run_df["Key Exchange Group"] == key_exchange_group) &
                            (current_run_df["Ciphersuite"] == ciphersuite)
                        ]

                        # Separate the first-use and reused-session rows
                        if current_run == 1:
                            first_use_combined_df = combination_df.iloc[0:1]
                            reused_combined_df = combination_df.iloc[1:2]
                            
                        else:
                            first_use_combined_df = pd.concat([first_use_combined_df, combination_df.iloc[0:1]])
                            reused_combined_df = pd.concat([reused_combined_df, combination_df.iloc[1:2]])

                    # Initialise the average rows for the current combination
                    first_use_combined_row = [classic_sig, key_exchange_group, ciphersuite, ""]
                    reused_combined_row = [classic_sig, key_exchange_group, ciphersuite, "*"]

                    # Remove any runs that contain an inf value for the current signature/group/ciphersuite combination
                    valid_first_use_combined_df = first_use_combined_df[~first_use_combined_df.isin([np.inf, -np.inf]).any(axis=1)]
                    valid_reused_combined_df = reused_combined_df[~reused_combined_df.isin([np.inf, -np.inf]).any(axis=1)]

                    # Calculate the number of runs used in the average for the current combination
                    first_runs_used = len(valid_first_use_combined_df)
                    reused_runs_used = len(valid_reused_combined_df)

                    # Calculate the average for each metrics column
                    for column in self.col_headers['classic_headers']:

                        # Check if the current column is one that should be averaged
                        if column in self.col_headers['classic_headers'][:4]:
                            continue

                        # Handle instances where there are no valid runs for the current combination
                        if valid_first_use_combined_df.empty:
                            first_use_combined_row.append("N/A")
                        else:
                            first_use_combined_row.append(float(valid_first_use_combined_df[column].mean()))

                        if valid_reused_combined_df.empty:
                            reused_combined_row.append("N/A")
                        else:
                            reused_combined_row.append(float(valid_reused_combined_df[column].mean()))

                    # Add the total runs and runs used in average to the end of the average rows
                    first_use_combined_row.append(first_runs_used)
                    first_use_combined_row.append(self.num_runs)
                    reused_combined_row.append(reused_runs_used)
                    reused_combined_row.append(self.num_runs)

                    # Append the average rows to the main dataframe
                    classic_avg_df.loc[len(classic_avg_df)] = first_use_combined_row
                    classic_avg_df.loc[len(classic_avg_df)] = reused_combined_row

        # Output the calculated averages to a csv file
        avg_out_filename = f"classic_results_avg.csv"
        avg_out_filepath = os.path.join(self.dir_paths['classic_handshake_results'], avg_out_filename)
        classic_avg_df.to_csv(avg_out_filepath, index=False)

    #------------------------------------------------------------------------------
    def get_speed_algs(self, temp_filename, result_dir):
        """ Method for getting the algorithms present in the speed results files """

        # Setting filepath for the current algorithm file
        temp_alg_filepath = os.path.join(result_dir, temp_filename)

        # Getting algorithms present in the current speed file
        temp_alg_df = pd.read_csv(temp_alg_filepath)
        algs = temp_alg_df["Algorithm"].to_list()

        return algs

    #------------------------------------------------------------------------------
    def get_alg_speed_avgs(self, target_prefix, result_dir, alg, headers):
        """ Method for calculating the average TLS speed metrics for a single algorithm across all test runs. """

        # Create the combined dataframe for the current algorithm and set the average row variable
        combined_df = pd.DataFrame(columns=headers)

        # Define the average row variable for the current algorithm
        speed_avg_row = []

        # Loop through the runs to get averages for the alg type
        for run_num in range(1, self.num_runs+1):

            # Set the filename and path for the current type and run
            current_filename = f"{target_prefix}_{run_num}.csv"
            current_filepath = os.path.join(result_dir, current_filename)

            # Pull in the algorithm values for the current run and alg
            current_run_df = pd.read_csv(current_filepath)
            current_run_df = current_run_df[current_run_df["Algorithm"] == alg]

            # Add  algorithm values to the combined dataframe that will be used to get averages for the alg across runs
            if run_num == 1:
                combined_df = current_run_df
            else:
                combined_df = pd.concat([combined_df, current_run_df.iloc[0:1]])

        # Loop through the headers to get the average for each column and append to the average row
        for column in headers:
            if column == headers[0]:
                continue
            else:
                speed_avg_row.append(float(combined_df[column].mean()))

        return speed_avg_row

    #------------------------------------------------------------------------------
    def gen_pqc_speed_avgs(self, speed_headers):
        """ Method for taking in the provided TLS speed results and generating an 
            average for all the runs for the machine-ID included in the results 
            paths """
        
        # Define the alg and test types for the TLS speed averages
        test_types = ["pqc", "hybrid"]
        alg_types = ["kem", "sig"]

        # Loop through the test types and alg types and process averages for speed metrics
        for test_type in test_types:
            for alg_type in alg_types:

                # Set the file prefix depending on test type
                pqc_fileprefix = "tls_speed" if test_type == "pqc" else "tls_speed_hybrid"
                target_prefix = f"{pqc_fileprefix}_{alg_type}"

                # Define the directory list for the current test type
                result_dir = self.dir_paths["speed_types_dirs"][test_type][1]

                # Get the algorithms present for the current test/alg type being processed
                temp_filename = f"{target_prefix}_1.csv"
                algs = self.get_speed_algs(temp_filename, result_dir)

                # Set the headers used in the CSV files based on alg_type and create a dataframe
                pqc_speed_headers = speed_headers["pqc_speed"]
                headers = pqc_speed_headers[0] if alg_type == "kem" else pqc_speed_headers[1]
                speed_avg_df = pd.DataFrame(columns=headers)

                # Loop through the algs to get combined average dataframes
                for alg in algs:

                    # Get the average row for the current algorithm across all runs and append to the main average dataframe
                    speed_avg_row = self.get_alg_speed_avgs(target_prefix, result_dir, alg, headers)
                    speed_avg_row.insert(0, alg)
                    speed_avg_df.loc[len(speed_avg_df)] = speed_avg_row

                # Export the TLS speed averages to csv file
                speed_avg_filename = f"{target_prefix}_avg.csv"
                speed_avg_filepath = os.path.join(result_dir, speed_avg_filename)
                speed_avg_df.to_csv(speed_avg_filepath, index=False)

    #------------------------------------------------------------------------------
    def gen_classic_speed_avgs(self, speed_headers):
        """ Method for generating average TLS speed metrics for the classical signature and key exchange result types. """

        # Define the alg_types and sub_alg types for classic speed averages
        result_type = {
            "sig": ["ec", "rsa"],
            "key_exchange": ["ecdh", "xdh"]
        }

        # Loop through each of the alg types and sub-alg types to process the classic speed averages
        for alg_type, sub_algs in result_type.items():
            for sub_alg_type in sub_algs:

                # Define the result directory and filename prefix for the current alg type and sub-alg type
                result_dir = self.dir_paths["speed_types_dirs"]["classic"][1]
                classic_fileprefix = f"tls_speed_classic_{alg_type}_{sub_alg_type}"

                # Get the list of algorithms present in run 1 file for the current alg type and sub-alg type
                temp_filename = f"{classic_fileprefix}_1.csv"
                algs = self.get_speed_algs(temp_filename, result_dir)

                # Set the headers used in the CSV files based on alg_type and create a dataframe
                headers = speed_headers["classic_speed"][sub_alg_type]
                speed_avg_df = pd.DataFrame(columns=headers)

                # Loop through each of the algorithms and read in that algs results across the run files
                for alg in algs:

                    # Get the average row for the current algorithm across all runs and append to the main average dataframe
                    speed_avg_row = self.get_alg_speed_avgs(classic_fileprefix, result_dir, alg, headers)
                    speed_avg_row.insert(0, alg)
                    speed_avg_df.loc[len(speed_avg_df)] = speed_avg_row

                # Export the classic TLS speed averages to csv file
                speed_avg_filename = f"{classic_fileprefix}_avg.csv"
                speed_avg_df.to_csv(f"{result_dir}/{speed_avg_filename}", index=False)

#------------------------------------------------------------------------------------------------------------------------------
class EnergyAverager:

    #------------------------------------------------------------------------------
    def __init__(self, dir_paths, num_runs):
        """ Class for condensing per-run energy result data into grouped metrics.
            It provides methods for condensing the per-run energy results into a 
            single row per algorithm/operation combination, with min, max, average, 
            and standard deviation values for the periodic poll readings, and totals
            calculated from the initial and final measurement readings. """

        # Set the global class variables used in the class methods
        self.dir_paths = dir_paths
        self.num_runs = num_runs
        self.metric_col_names = ["Voltage (V)", "Current (A)", "Power (W)", "mWh", "mAh", "Joules", "Elapsed Time (ms)"]
        self.poll_metric_col_names = ["Voltage (V)", "Current (A)", "Power (W)"]
        self.total_metric_col_names = ["mWh", "mAh", "Joules", "Elapsed Time (ms)"]

    #------------------------------------------------------------------------------
    def condensed_col_formatter(self, df_col_headers):
        """ Helper method for formatting the condensed column headers based on the 
            default column headers from the per-run energy results. It creates new 
            column headers for the condensed dataframe, including min, max, average, 
            and standard deviation for poll metrics, totals for total metrics, and
            the total record, poll sample, and fresh reading counts. """

        # Find the first metrics column index to know where the actual results start from
        first_metric_col_index = None
        for index, column in enumerate(df_col_headers):
            if "Voltage" in column:
                first_metric_col_index = index
                break

        # Ensure that the first metric column index was found, otherwise exit with an error
        if first_metric_col_index is None:
            print("[ERROR] - Unable to find first metric column while formatting condensed energy columns")
            sys.exit(1)

        # Create the base condensed column headers list with the non-metric columns
        condensed_col_headers = df_col_headers[:first_metric_col_index]

        # Starting from the first metric column, format aggregated columns by metric type (poll vs total)
        for column in df_col_headers[first_metric_col_index:]:

            # Determine if the current column is a poll metric or a total metric and format accordingly
            if column in self.poll_metric_col_names:
                condensed_col_headers.extend([f"{column} Min", f"{column} Max", f"{column} Avg", f"{column} Std. Dev"])

            elif column in self.total_metric_col_names:
                condensed_col_headers.append(f"Total {column}")
        
        # Add the total energy reading count and poll sample counts columns to the end of the headers list
        condensed_col_headers.append("Total Record Count")
        condensed_col_headers.append("Poll Sample Count")
        condensed_col_headers.append("Fresh Reading Count")

        return condensed_col_headers
    
    #------------------------------------------------------------------------------
    def df_run_condenser(self, run_df, non_metric_columns):
        """ Method for condensing per-run energy results into one row per
            algorithm/operation combination. The first and last readings in each
            group define the measurement boundaries. Totals are calculated as the
            final reading minus the initial reading. The periodic readings between
            them are used to calculate the minimum, maximum, average and standard
            deviation for each poll metric. The first periodic reading and each
            periodic reading where the voltage, current or power differs from the
            reading before it are also counted as the fresh reading count. """
        
        # Create the column headers for the condensed dataframe
        df_col_headers = run_df.columns.to_list()
        col_headers = self.condensed_col_formatter(df_col_headers)

        # Define the condensed rows list to store each row of calculated condensed values
        all_condensed_rows = []

        # Loop through each group of testing params in the run_df to calculate condensed values
        for test_params, group_df in run_df.groupby(non_metric_columns):

            # Create the base condensed row for the current test params
            condensed_row = dict(zip(non_metric_columns, test_params))

            # Separate the poll and total columns and remove measurement boundary rows (relies on each group's rows staying in result file order)
            poll_cols_df = group_df[self.poll_metric_col_names]
            poll_cols_df = poll_cols_df.iloc[1:-1]
            total_cols_df = group_df[self.total_metric_col_names]

            # Calculate the number of total and poll records and add it to condensed row
            poll_records_count = len(poll_cols_df)
            total_records_count = len(group_df)
            condensed_row["Poll Sample Count"] = poll_records_count
            condensed_row["Total Record Count"] = total_records_count

            # Count the first periodic reading and each periodic reading where any poll metric differs from the previous periodic reading
            fresh_reading_count = poll_cols_df.ne(poll_cols_df.shift()).any(axis=1).sum()
            condensed_row["Fresh Reading Count"] = int(fresh_reading_count)

            # Calculate the condensed values for the poll metrics if there is enough records
            if poll_records_count > 0:

                # Create the condensed row entries for each poll metric
                for metric in self.poll_metric_col_names:

                    # Get the row of reading values for the current row
                    readings = poll_cols_df[metric]

                    # Calculate the condensed values (if there is not enough records for std. set value as 0)
                    condensed_row[f"{metric} Min"] = readings.min()
                    condensed_row[f"{metric} Max"] = readings.max()
                    condensed_row[f"{metric} Avg"] = readings.mean()
                    condensed_row[f"{metric} Std. Dev"] = 0.0 if poll_records_count == 1 else readings.std(ddof=1)

            # Calculate the condensed values for the total metric columns
            if total_records_count >= 2:

                # Subtract the initial reading from the final reading for each metric column in the condensed row
                measurement_totals = total_cols_df.iloc[-1] - total_cols_df.iloc[0]
                for metric in self.total_metric_col_names:
                    condensed_row[f"Total {metric}"] = measurement_totals[metric]

            # Add the calculated condensed row into the main row storage
            all_condensed_rows.append(condensed_row)

        # Build the condensed dataframe using the calculated rows
        condensed_df = pd.DataFrame(all_condensed_rows, columns=col_headers)

        return condensed_df
