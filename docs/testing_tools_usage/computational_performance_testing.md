# Automated PQC Computational Performance Benchmarking Tool - Usage Guide <!-- omit from toc -->

## Overview <!-- omit from toc -->
This guide provides detailed instructions for using the automated Post-Quantum Cryptographic (PQC) computational performance testing tool. It allows users to gather benchmarking data for PQC algorithms using the Open Quantum Safe (OQS) Liboqs library. It automatically collects raw performance data in CSV and text formats, which can then be parsed into structured, analysis-ready results using the included Python scripts.

If you wish to perform PQC computational energy usage testing, please refer to the [PQC Energy Usage Testing Guide](./pqc_energy_usage_testing.md) for further details.

### Contents <!-- omit from toc -->
- [Supported Hardware](#supported-hardware)
- [Supported PQC Algorithms](#supported-pqc-algorithms)
- [Performing PQC Computational Performance Testing](#performing-pqc-computational-performance-testing)
  - [Running the Testing Script](#running-the-testing-script)
  - [Configuring Testing Parameters](#configuring-testing-parameters)
  - [Configuring the System Performance State](#configuring-the-system-performance-state)
- [Outputted Results](#outputted-results)
- [Useful External Documentation](#useful-external-documentation)

## Supported Hardware
The automated testing tool is currently only supported on the following devices:

- x86 Linux Machines using a Debian-based operating system
- ARM Linux devices using a 64-bit Debian-based Operating System

## Supported PQC Algorithms
This tool supports all PQC algorithms available through the Liboqs library. However, there are some limitations to this that should be considered when using the computational performance testing tool. 

For a full list of algorithms currently supported in this project’s performance testing suite, see:

[Supported Algorithms](../supported_algorithms.md)

## Performing PQC Computational Performance Testing

### Running the Testing Script
The automated test script is located in the `scripts/test_scripts` directory and can be launched using the following command:

```
./pqc_performance_test.sh
```

When executed, the testing script will prompt you to configure the benchmarking parameters.

### Configuring Testing Parameters
Before testing begins, the script will prompt you to configure a few testing parameters, which include:

- Should the results have a custom Machine-ID assigned to them?
- The number of times each test should be run to allow for a more accurate average calculation.

#### Machine-ID Assignment <!-- omit from toc -->
The first testing option is:

```
Do you wish to assign a custom Machine-ID to the performance results? [y/n]?
```

Selecting `y` (yes) allows you to assign a Machine-ID, which is used by the parsing scripts to organise and distinguish results from different systems, which is useful for cross-device or cross-architecture comparisons. If you select `n` (no), the default Machine-ID of 1 will be applied.

#### Assigning Number of Test Runs <!-- omit from toc -->
The second testing parameter is the number of test runs that should be performed. The script will present the following option:

```
Enter the number of test runs required:
```

Enter a valid integer to specify how many times each test should run. A higher number of runs will increase the total testing time, especially on resource-constrained devices, but it also improves the accuracy of the resulting performance averages.

### Configuring the System Performance State
By default, computational performance testing uses the current system performance settings. To set the CPU governor to `performance` and pin the speed tests to a target CPU core, run the following command.

```
./pqc_performance_test.sh --configure-system-state
```

To manually choose which CPU governor and core are used for testing, pass both the following flags.

```
./pqc_performance_test.sh --configure-system-state --use-custom-sys-state
```

The selected CPU core is applied to the Liboqs KEM and signature speed tests. The Valgrind memory tests use the process's existing CPU affinity. This is due to the fact that memory usage is not affected by CPU frequency scaling.

If another test holds the CPU governor lock or a saved governor backup remains from an earlier run, the script shows the current governor if available and asks whether to continue with CPU core selection only or exit. The run holding the lock may restore the governor while the core-only test is still running. For details on recovering a leftover backup, see [Restoring Saved CPU Governor Settings](../developer_information/project_scripts.md#restoring-saved-cpu-governor-settings).

If configuration fails and you choose to continue, the script restores any governor settings it saved and pins the speed tests to the default target CPU core.

## Outputted Results
After testing completes, raw performance results are saved to the following directory:

`test_data/up_results/computational_performance/machine_x`

Where `machine_x` refers to the assigned Machine-ID. If no ID was specified, the default ID of 1 is used.

By default, the testing script will automatically trigger the parsing system upon completion. It passes the Machine-ID and total number of test runs to the parsing tool, which then processes the raw output into structured CSV files.

These parsed results are saved in:

`test_data/results/computational_performance/machine_x`

To skip automatic parsing and only output the raw test results, pass the `--disable-result-parsing` flag when launching the test script:

```
./pqc_performance_test.sh --disable-result-parsing
```

For complete details on parsing functionality and a breakdown of the collected computational performance metrics, refer to the following documentation:

- [Parsing Performance Results Usage Guide](../performance_results/parsing_scripts_usage_guide.md)
- [Performance Metrics Guide](../performance_results/performance_metrics_guide.md)

## Useful External Documentation
- [Liboqs Webpage](https://openquantumsafe.org/liboqs/)
- [Liboqs GitHub Page](https://github.com/open-quantum-safe/liboqs)
- [Latest liboqs Release Notes](https://github.com/open-quantum-safe/liboqs/blob/main/RELEASE.md)
- [Valgrind Massif Tool](https://valgrind.org/docs/manual/ms-manual.html)
