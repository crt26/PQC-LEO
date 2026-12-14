# PQC TLS Handshake Energy Usage Testing Guide <!-- omit from toc -->
This document serves as a comprehensive guide for conducting the automated TLS handshake energy usage testing using the tools provided by PQC-LEO. It covers the general requirements for using the testing scripts and details on how to run the testing script.

Please ensure you have read through the information provided within the main [Energy Usage Testing Guide](../../testing_tools_usage/pqc_energy_usage_testing.md) before proceeding, as it provides important information on setting up and configuring the overall testing environment.

### Contents <!-- omit from toc -->
- [Testing Tool Overview](#testing-tool-overview)
- [Differences from Standard TLS Handshake Testing](#differences-from-standard-tls-handshake-testing)
- [Preparing the Testing Environment](#preparing-the-testing-environment)
- [Running the TLS Handshake Energy Usage Testing](#running-the-tls-handshake-energy-usage-testing)
- [Configuring the Testing Parameters](#configuring-the-testing-parameters)
- [Outputted Results](#outputted-results)

## Testing Tool Overview
The automated TLS handshake energy usage testing utilises the same automation scripts that are used for standard TLS handshake testing, with additional functionality for energy usage testing. The main script responsible for conducting the TLS handshake energy usage testing is the `pqc_tls_performance_test.sh` script located in the `scripts/test_scripts` directory. The automated energy usage testing functionality is integrated into the existing TLS handshake testing when the relevant command line argument `--enable-energy-testing` is passed to the script, which enables the energy usage testing features.

This testing provides insight into the energy usage of using PQC, Hybrid-PQC, and classical algorithms within the context of a TLS handshake. By default, the client sets the CPU governor to `performance` and pins its TLS handshake tests to a target CPU core. This helps improve consistency for energy usage evaluation, although background processes and thermal throttling can still affect measurements. Additionally, a **60 second** baseline energy usage reading is taken by default before the testing process begins, which serves as a reference point for evaluating the energy consumption of the cryptographic operations.

The baseline measurement duration can be configured by passing `--energy-baseline-duration=<TIME>` alongside `--enable-energy-testing` when calling the client machine script. The specified duration must be a positive whole number of seconds. The script will report an error if the baseline duration flag is passed without energy usage testing being enabled.

Energy usage metrics are stored on the collection machine and, by default, parsed there into structured CSV files after the collection session completes.

> **Notice:** Support for automated configuration of a system fan is not currently available in the provided testing scripts. This is due to the variety of system types and fan control methods available, making a universal solution challenging. Future versions aim to address this limitation. It is **highly recommended** to manually configure the system fan (if applicable) to a fixed speed before testing to prevent variances in the fan speed during testing impacting the system's power draw, skewing the energy usage results.

## Differences from Standard TLS Handshake Testing
Whilst the TLS handshake energy usage testing utilises the same testing scripts and general testing process as the standard TLS handshake testing, there are some differences to be aware of when using the TLS handshake energy usage testing compared to the standard TLS handshake testing. These differences include:

- TLS speed testing is not performed on the client machine when energy usage testing is enabled

- Energy usage metrics are collected and stored for parsing on the collection machine. The user can also store the handshake performance results by selecting yes when prompted during client machine configuration.

> **Please note:** If you choose to store the handshake performance results, the client holds them in memory and writes and flushes the results file between measurements. Energy testing requires a writeable tmpfs mount at `/dev/shm` to store `s_time` error output for checking after each measurement. Other client activity and disk-backed swap can still cause disk I/O during measurements.

## Preparing the Testing Environment
The automated TLS handshake energy usage testing utilises the same automation scripts that are used for standard TLS handshake testing, with additional functionality for energy usage testing. Therefore, the environment setup for this category of testing is the same as the environment setup for the standard TLS handshake testing, with the addition of setting up the energy meter and collection machine for energy usage testing.

It is advised that you first configure the energy meter and collection machine for energy usage testing and then configure the TLS handshake testing. Once you have reached the point of enabling the client machine for TLS handshake testing, please return to this guide to continue with enabling the energy usage testing functionality for the TLS handshake testing.

Please refer to the [TLS Performance Testing Guide](../tls_performance_testing.md) for details on setting up the environment for TLS handshake testing, and refer to the [Energy Usage Testing Guide](../pqc_energy_usage_testing.md) for details on setting up the energy meter and collection machine for energy usage testing.

For client-only energy usage measurements, run the TLS client and server on separate machines. Use the loopback interface if you want the readings to include both workloads on the same machine.

## Running the TLS Handshake Energy Usage Testing
The TLS handshake energy usage testing follows the same overall process as the standard TLS handshake testing. The only additional step is to launch the energy metric collector script on the collection machine and configure it for TLS handshake energy usage testing. For the standard TLS handshake testing setup and execution steps, refer to the [TLS Performance Testing Guide](../tls_performance_testing.md).

When initiating the collection machine script, please ensure to select the `TLS Handshake Performance Energy Testing` collection type when prompted by the script. This will ensure that the collection machine is configured for TLS handshake energy usage testing.

Once the collection machine is configured and the server machine is ready for TLS handshake testing, run the test script on the client machine as usual, but include the `--enable-energy-testing` flag when calling the `pqc_tls_performance_test.sh` script.

This flag enables the energy usage testing functionality within the script. It allows the client-side test script to signal the collection machine to poll the energy meter at the appropriate points during testing, while also ensuring that the system state is configured correctly for energy usage measurements.

Example command on the client machine:

```bash
./pqc_tls_performance_test.sh --enable-energy-testing
```

Pass `--use-custom-sys-state` alongside `--enable-energy-testing` to choose the client governor and CPU core. To configure the server system state as well, use the options described in [Configuring the System Performance State](../tls_performance_testing.md#configuring-the-system-performance-state).

> **Please note** that when the client is given an IPv4 loopback address such as `127.0.0.1`, the script warns that the energy readings will include both the client and server workloads and asks whether to continue.

An example of using this flag to gather a baseline measurement for 120 seconds is as follows:

```bash
./pqc_tls_performance_test.sh --enable-energy-testing --energy-baseline-duration=120
```

The time the client machine waits for a reply from the collector can be configured by passing `--custom-energy-control-reply-timeout=<MS>` alongside `--enable-energy-testing` when calling the client machine script. For details on this flag, please refer to [Collector Reply Timeout](../pqc_energy_usage_testing.md#collector-reply-timeout).

## Configuring the Testing Parameters
The testing parameters for TLS handshake energy usage testing are configured using the same general process as standard TLS handshake testing. However, some standard TLS handshake testing parameters do not apply, and additional energy usage testing parameters must be configured when the `--enable-energy-testing` flag is passed to the client-side testing script.

During client configuration, the script asks whether the TLS handshake performance results should also be stored on the client machine. Selecting no stores only the energy usage results on the collection machine. Selecting yes enables client-side storage and parsing of the handshake performance results.

The following standard TLS performance testing parameters are handled differently when energy usage testing is enabled:

- Machine-ID configuration is requested only when TLS handshake performance results will be stored on the client machine. The Machine-ID for the energy usage results is configured independently on the collection machine.

- TLS speed testing parameters are excluded because TLS speed testing is not performed in this mode.

The control signaller parameters are configured before the Machine-ID and test durations. The control signaller is responsible for signalling the collection machine to poll the energy meter at the appropriate points during the testing process.

The user will be prompted to select one of the following control signalling methods:

1. Serial
2. Network

If serial signalling is selected, the serial port used for serial communication must be specified. If network signalling is selected, both the local IP address of the testing machine and the remote IP address of the collection machine must be specified.

For details on setting up the required communication environment for control signalling, refer to the [Energy Usage Testing Guide](../../testing_tools_usage/pqc_energy_usage_testing.md).

## Outputted Results
After testing completes, the raw output from the TLS handshake energy usage testing is stored on the collection machine in:

`test_data/up_results/energy_test_results/tls_handshake_energy_results/machine_x`

Where `machine_x` refers to the assigned Machine-ID. If no ID was specified, the default ID of 1 is used.

By default, the automated collection script will trigger the parsing system after the collection session has completed successfully. The parser processes the raw energy usage output into structured CSV files and saves them to the following directory.

`test_data/results/energy_test_results/tls_handshake_energy_results/machine_x`

The parsed TLS handshake energy results are separated into `classic`, `pqc`, and `hybrid_pqc` subdirectories.

The client script checks the result from OpenSSL `s_time` after the energy measurement has been saved. If this check fails and the collection session is cancelled, the saved raw result file will remain on the collection machine and the collection script will skip automatic result parsing.

If the user chooses to retain the TLS handshake performance results during client configuration, the raw results are stored on the client machine in:

`test_data/up_results/tls_performance/machine_x`

By default, the PQC TLS testing script parses these handshake results on the client after the suite completes, while skipping TLS speed parsing. The parsed performance results are stored in:

`test_data/results/tls_performance/machine_x`

The energy usage results on the collection machine and the optional handshake performance results on the client machine are parsed independently. To disable parsing of the optional client results, pass `--disable-result-parsing` to `pqc_tls_performance_test.sh` on the client. The collection script's flag below controls only energy result parsing.

To skip automatic parsing and only output the raw test results, pass the `--disable-result-parsing` flag when launching the collection machine script:

```
./energy_metric_collector.sh --disable-result-parsing
```

For complete details on parsing functionality and a breakdown of the collected energy usage metrics, refer to the following documentation:

- [Parsing Performance Results Usage Guide](../../performance_results/parsing_scripts_usage_guide.md)
- [Collected Energy Usage Metrics](../../performance_results/performance_metrics_guide.md#collected-energy-usage-metrics)
