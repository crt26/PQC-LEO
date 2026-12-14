# Automated PQC Energy Usage Testing Guide <!-- omit from toc -->

## Overview <!-- omit from toc -->
This document provides a general guide for using the automated energy usage testing tools provided by PQC-LEO. It covers the supported testing types, required hardware and software setup, energy meter configuration, control signalling between devices, and the general process followed when collecting energy usage metrics during automated tests.

The automated energy usage testing tools support PQC computational energy usage testing, TLS handshake energy usage testing, and TLS operations energy usage testing. These tools provide the mechanisms for coordinating and collecting energy usage metrics data during testing, and are designed to be used in conjunction with the `energy_collector_tools` provided by PQC-LEO.

The relevant automated energy usage testing scripts can be found in the `scripts/test_scripts` directory from the project's root.

### Contents <!-- omit from toc -->
- [Available Automated Testing Tools](#available-automated-testing-tools)
- [Software and Hardware Requirements](#software-and-hardware-requirements)
  - [General Requirements](#general-requirements)
  - [Supported Hardware](#supported-hardware)
  - [Supported Energy Meters](#supported-energy-meters)
- [Supported Algorithms](#supported-algorithms)
- [Automated Testing Process](#automated-testing-process)
- [Enabling Support for Test Control Signalling](#enabling-support-for-test-control-signalling)
  - [Network-Based Communication Channel](#network-based-communication-channel)
  - [Serial Communication Channel](#serial-communication-channel)
- [Preparing the Testing Environment](#preparing-the-testing-environment)
  - [Standard Testing Environment Layout](#standard-testing-environment-layout)
  - [Setting up the Energy Meter for Data Collection](#setting-up-the-energy-meter-for-data-collection)
  - [Preparing the Collection Machine for Data Collection](#preparing-the-collection-machine-for-data-collection)
- [Performing the Automated Energy Usage Testing](#performing-the-automated-energy-usage-testing)
- [Advanced Testing Options](#advanced-testing-options)
  - [Baseline Measurement Duration](#baseline-measurement-duration)
  - [Collector Reply Timeout](#collector-reply-timeout)
  - [Signing Message Length](#signing-message-length)
  - [Custom System Performance State Configuration](#custom-system-performance-state-configuration)
  - [Custom Control Signalling Ports](#custom-control-signalling-ports)
- [Additional Documentation](#additional-documentation)

## Available Automated Testing Tools
The automated testing scripts provided by PQC-LEO currently support three types of energy usage testing:

- PQC computational energy usage testing
- TLS handshake energy usage testing
- TLS operations energy usage testing

#### PQC Computational Energy Usage Testing
This testing category evaluates the energy usage of the raw cryptographic operations performed by the supported PQC algorithms provided by the Liboqs library. It supports key generation, encapsulation, and decapsulation testing for KEM algorithms, as well as key generation, signing, and verification testing for digital signature algorithms.

#### TLS Handshake Energy Usage Testing
This testing category evaluates the energy usage of supported PQC, Hybrid-PQC, and classical algorithms within a TLS 1.3 handshake. PQC and Hybrid-PQC testing uses signing-algorithm/KEM pairings, while classical testing uses every configured signing-algorithm/key-exchange-group/ciphersuite combination.

#### TLS Operations Energy Usage Testing
This testing category evaluates the energy usage of PQC, Hybrid-PQC, and classical algorithms when performing cryptographic operations through the OpenSSL command-line tool. This includes the overhead introduced by using these algorithms through the OpenSSL library. It supports key generation, encapsulation, and decapsulation for PQC/Hybrid-PQC KEMs; key generation, signing, and verification for PQC/Hybrid-PQC and classical digital signatures; and key generation and shared-secret derivation for classical key-exchange algorithms.

## Software and Hardware Requirements

### General Requirements
To utilise the automated testing script for PQC energy usage evaluation, there are a few general requirements and details to be aware of:

- On the testing machine, select installation mode `1` or `2` for computational testing, or mode `2` (or `3` with an existing computational setup) for TLS testing, and enable the energy usage testing tools when prompted. Use mode `4` for a collector-only machine.

- A supported energy meter must be properly set up and configured for use with the testing scripts. For details on supported energy meters and testing environment setup instructions, please refer to the [Supported Energy Meters](../energy_meter_guides/energy_meter_support.md).

- A sufficient form of communication between the testing and collection machine must be available and operational for control signalling to effectively take place. For details on the required communication setup and configuration, please refer to the [Enabling Support for Test Control Signalling](#enabling-support-for-test-control-signalling) section.

All setup modes use the [OpenSSL selection process for energy tools](../developer_information/project_dependencies.md#openssl-compatibility-for-energy-tools). The automated collector and computational energy scripts configure `LD_LIBRARY_PATH` for the project build when selected during setup; manual tool execution requires the library path configuration described in the tool usage guides.

### Supported Hardware
The automated testing tool is currently only supported on the following devices:

- x86 Linux Machines using a Debian-based operating system
- ARM Linux devices using a 64-bit Debian-based Operating System

To collect energy usage metrics during testing, a collection machine must be used in conjunction with the testing machine and energy meter. The collection machine must also be a supported device and must be able to communicate with the energy meter to collect the energy usage metrics data during testing.

### Supported Energy Meters
The automated energy testing scripts and collection tools provided by PQC-LEO are designed to support a variety of energy meters. However, current support is limited. The tools have been developed to allow users to add support for new energy meters with relative ease, while continued development aims to provide support for additional energy meters in the future.

For details on the currently supported energy meters and instructions for configuring them for use with the testing scripts, please refer to the following documentation:

[Supported Energy Meters](../energy_meter_guides/energy_meter_support.md)

For details on how to add support for new energy meters, please refer to the following documentation:

[Integrating New Energy Meters](../developer_information/energy_collector_APIs/integrating_new_energy_meters.md)

## Supported Algorithms
The algorithms supported for energy usage testing depend on the testing category, as detailed below.

Computational energy testing covers PQC algorithms from Liboqs. TLS handshake and TLS operations energy testing cover PQC, Hybrid-PQC, and classical algorithms. Classical TLS operations energy testing includes all configured classical digital signature and key-exchange algorithms. The following OpenSSL Hybrid-PQC KEMs are exceptions and are not supported by TLS operations energy testing because the required key encoders are unavailable:

- X25519MLKEM768
- X448MLKEM1024
- SecP256r1MLKEM768
- SecP384r1MLKEM1024
- curveSM2MLKEM768

For RSA signature measurements, the TLS operations energy test explicitly selects PSS padding. This permits separate results for generic RSA keys (`RSA_*`) and RSA-PSS-restricted keys (`RSA-PSS_*`), which the standard `openssl speed` command cannot test as distinct categories.

For further details on supported algorithms, please refer to the following documentation:

[Supported Algorithms](../supported_algorithms.md)

## Automated Testing Process
The testing machine and collection machine use the configured control signalling channel to coordinate the collection of energy usage metrics for each test.

<img src="../_doc_images/energy_automated_testing_process.png" alt="Automated energy testing process" width="800">

Before each test begins, the testing machine sends `GETREADY` to the collection machine. The collector will create the result file and take a baseline reading before sending `READY`, which signals that the test can begin. The collector continues to poll the energy meter during the test. Once the test has completed, the testing machine sends `STOP` and waits for `SAVED`, which confirms that the collector has taken the final reading and closed the result file. This process is repeated for each measurement. The testing machine sends `END` once the final measurement has been saved.

## Enabling Support for Test Control Signalling
Currently the control signalling process can utilise either a network-based communication channel or a serial communication channel. The following sub-sections provide an overview of the general steps that should be taken to support the use of each type of communication channel for control signalling when using the automated testing scripts.

### Network-Based Communication Channel
To use network-based communication for control signalling, the testing machine and the collection machine must have a network connection that allows them to communicate with each other. Currently, the control signalling process uses UDP packets to send signals, with support for TCP packets to be added in the future.

By default, the following ports are used for network-based control signalling when using the automated testing scripts and should be open and available for use on both the testing machine and the collection machine:

| **Port Usage**    | **Default UDP Port** |
|-------------------|----------------------|
| Collector Machine | 26000                |
| Testing Machine   | 26001                |

For details on configuring custom network ports on the testing and collection machines, please refer to [Custom Control Signalling Ports](#custom-control-signalling-ports).

During operation, the user will be prompted to enter the following information to configure the network-based communication channel when calling the automated testing scripts:

- The local IP address to be used for listening for incoming control signals
- The remote IP address to be used for sending control signals to

### Serial Communication Channel
A bidirectional serial connection must be established between the testing machine and the collection machine to allow for control signalling to take place. The serial connection must also be configured to use a baud rate of 115200, with support for other baud rates to be added in the future. There are several methods by which this connection can be established, including using a USB-to-UART adapter or a direct UART connection between the two devices. The specific method used will depend on the hardware requirements of the devices being used. The tools available within PQC-LEO for serial communication are **limited to Linux operating systems** only.

**Please refer to documentation specific to your device on enabling UART support and establishing a serial connection** between the testing machine and the collection machine for details on how to set up a serial connection for control signalling. During operation, the user will be prompted to select which serial port to use during testing.

## Preparing the Testing Environment
Before using the automated testing scripts for energy usage evaluations, the testing environment must be properly prepared and configured. The following section provides an overview of the general steps that should be taken to prepare the testing environment for energy usage testing.

It is important to note that if using the `energy_collector_tools` outside of the provided automation scripts, the way in which the testing environment is prepared and configured may differ. Please refer to the relevant energy meter and collection tools documentation for details on how to prepare and configure the testing environment when using the energy collector tools outside of the provided automation scripts. Links to the relevant documentation can be found in the [Additional Documentation](#additional-documentation) section of this guide.

This section provides the general steps to configure the environment for testing, so please review the following sub-sections carefully to understand the necessary steps to prepare the testing environment for energy usage testing using the automated testing scripts. This section provides guidance on the following steps:

- Details on the standard testing environment device setup
- Guidance on setting up the energy meter for data collection
- Guidance on preparing the collection machine for data collection

### Standard Testing Environment Layout
When using the automated testing scripts and collection tools provided by PQC-LEO, the testing environment will follow this general structure:

<img src="../_doc_images/energy_env_setup.png" alt="Energy testing environment layout" width="800">

How the energy meter is accessed and utilised will differ depending on the specific energy meter being used and the way in which it is set up. For details on how to set up and configure supported energy meters for use with the automated testing scripts, please refer to the [Supported Energy Meters](../energy_meter_guides/energy_meter_support.md) guide.

### Setting up the Energy Meter for Data Collection
Before starting the collector, connect the energy meter to the collection machine and ensure that the account running the collector has permission to access it. The required setup depends on the selected meter and its connection method.

For instructions specific to the selected meter, please refer to its usage guide listed under [Supported Energy Meters](../energy_meter_guides/energy_meter_support.md).

### Preparing the Collection Machine for Data Collection
After the energy meter is properly connected to the collection machine, the following script located in the `scripts/test_scripts` directory can be used to start the energy usage data collection process on the collection machine:

```
./energy_metric_collector.sh
```

This script provides an automated interface for the `collector` program included within the PQC-LEO `energy_collector_tools`. It is possible to use the `collector` program directly without using the `energy_metric_collector.sh` script, but the script provides a more user-friendly interface for easily starting and configuring the collection process. For details on how to use the `collector` program directly, please refer to the [energy collector tools usage guide](../project_tools_guides/energy_collector_usage_guide.md).

Once the script has been called, the user will then be prompted to enter in the following parameters to configure the collection process:

- Which test collection type is being performed (out of the supported energy usage testing types)
- Whether the results should have a custom Machine-ID assigned to them
- The number of test runs to use when parsing the collected results

After these parameters have been entered, the script will prompt the user to configure the communication channel that will be used for control signalling between the testing machine and the collection machine. For details on how to set up the communication channel, please refer to [Enabling Support for Test Control Signalling](#enabling-support-for-test-control-signalling).

Finally, after the communication channel has been configured, the script will prompt the user to select which supported energy meter type will be used for data collection. After the meter type has been selected, the remaining device-specific communication setup prompts are shown (for example selecting the serial port used by the meter). This process may differ between devices, so please refer to the relevant energy meter documentation for details on configuration steps. Start the testing machine once the collector displays that it is waiting for its first connection.

## Performing the Automated Energy Usage Testing
After the testing environment has been properly prepared and configured, the automated energy usage testing can be initiated. The process will differ depending on the specific type of energy usage testing being performed.

Please refer to the following guides for details on how to perform each of the supported testing types:

- [PQC Computational Energy Usage Testing Guide](./energy_usage_testing_guides/comp_energy_usage_testing.md)
- [TLS Handshake Energy Usage Testing Guide](./energy_usage_testing_guides/tls_handshake_energy_usage_testing.md)
- [TLS Operations Energy Usage Testing Guide](./energy_usage_testing_guides/tls_operations_energy_usage_testing.md)

Once testing has been completed, the collected energy usage metrics will be available on the collection machine. By default, the collection script will parse the results once the collector exits successfully. Please refer to the **Outputted Results** section of the relevant testing guide for details on where the results are stored.

Short tests can produce zero energy totals or blank voltage, current and power statistics. See [Collected Energy Usage Metrics](../performance_results/performance_metrics_guide.md#collected-energy-usage-metrics) for details on how to interpret these values.

If the collector receives `ABORT`, it will discard any open measurement and exit with an error, so the collection script will skip automatic parsing. Stopping the collector manually can leave an incomplete raw result file. Remove that file from the raw results directory before parsing manually, as the parser can accept an incomplete file with two or more readings. Previously saved raw result files will remain available on the collection machine.

## Advanced Testing Options
The following advanced testing options can be enabled by passing the relevant command line arguments to the automated testing scripts:

- Baseline Measurement Duration
- Collector Reply Timeout
- Signing Message Length
- Custom System Performance State Configuration
- Custom Control Signalling Ports

### Baseline Measurement Duration
By default, the computational, TLS handshake, and TLS operations energy testing tools will gather a baseline measurement for **60 seconds** before beginning testing. This duration can be configured by passing `--energy-baseline-duration=<TIME>` when calling the testing machine script. The specified duration must be a positive whole number of seconds. No additional flag is required on the collection machine, as it will continue recording until the testing machine sends the stop signal.

Examples of using this flag to gather a baseline measurement for 120 seconds in each testing category are as follows:

```bash
./pqc_performance_energy_test.sh --energy-baseline-duration=120
./pqc_tls_performance_test.sh --enable-energy-testing --energy-baseline-duration=120
./tls_operations_energy_test.sh --energy-baseline-duration=120
```

When configuring the baseline duration for TLS handshake energy usage testing, the `--energy-baseline-duration` flag must be passed alongside `--enable-energy-testing` when calling the client machine script. The script will report an error if energy usage testing has not been enabled. The handshake test duration and energy meter polling interval are configured separately.

The baseline measurement duration can also be configured when using the standalone `comp_energy_tester` tool. Please refer to the [Computational Energy Tester Tool Usage Guide](../project_tools_guides/comp_energy_tester_usage_guide.md#configuring-the-baseline-duration) for further information on using this functionality.

### Collector Reply Timeout
By default, the testing machine will wait up to **30000 milliseconds** (30 seconds) for each control reply from the collection machine. This duration can be configured by passing `--custom-energy-control-reply-timeout=<MS>` when calling the testing machine script for either serial or network control signalling. The specified value must be a whole number from `0` to `2147483647` milliseconds. A value of `0` allows the testing machine to wait indefinitely. The collection machine waits indefinitely for incoming commands.

```bash
./pqc_performance_energy_test.sh --custom-energy-control-reply-timeout=45000
./pqc_tls_performance_test.sh --enable-energy-testing --custom-energy-control-reply-timeout=45000
./tls_operations_energy_test.sh --custom-energy-control-reply-timeout=45000
```

When performing TLS handshake energy usage testing, pass this flag alongside `--enable-energy-testing` when calling the client machine script. The configured timeout applies to the energy collection control signalling. The client and server use a separate channel for coordinating the TLS tests.

### Signing Message Length
By default, the computational and TLS operations energy usage tests use a **50-byte** message for signing and verification. This length can be configured by passing `--set-signing-message-length=<BYTES>` when calling the testing machine script. The specified length must be a positive whole number of bytes.

```bash
./pqc_performance_energy_test.sh --set-signing-message-length=128
./tls_operations_energy_test.sh --set-signing-message-length=128
```

### Custom System Performance State Configuration
By default, the testing scripts configure the system performance state for energy usage testing by setting the CPU governor to `performance` and pinning the benchmarks to a target CPU core. For TLS handshake energy usage testing, passing `--enable-energy-testing` enables this configuration on the client. To choose the governor and CPU core when prompted, pass `--use-custom-sys-state` to the testing script.

An example of using this flag when launching the testing script is as follows:

```
./pqc_performance_energy_test.sh --use-custom-sys-state
```

The scripts restore the governor settings saved by the run during cleanup. If system state configuration fails and you choose to continue, the script restores any settings it saved and selects the default target CPU core.

If another test holds the CPU governor lock or a saved governor backup remains from an earlier run, the testing script shows the current governor if available and asks whether to continue with CPU core selection only or exit. If the run holding the lock finishes during the core-only test, the governor can change while energy usage is being measured. For details on recovering a leftover backup, see [Restoring Saved CPU Governor Settings](../developer_information/project_scripts.md#restoring-saved-cpu-governor-settings).

### Custom Control Signalling Ports
By default, the automated testing scripts for energy usage evaluations use set UDP ports for network-based control signalling between the testing machine and the collection machine.

On the testing machine, pass `--use-custom-eng-control-ports` to the energy testing script and provide the custom ports when prompted. For TLS handshake testing, pass this flag alongside `--enable-energy-testing` on the client machine.

The following example configures custom ports for computational energy usage testing.

```bash
./pqc_performance_energy_test.sh --use-custom-eng-control-ports
```

On the collection machine, pass the same flag to the collection script. Select network control signalling and enter the custom local and remote ports when prompted.

```bash
./energy_metric_collector.sh --use-custom-eng-control-ports
```

The collection machine's local port should match the testing machine's remote port, and the collection machine's remote port should match the testing machine's local port.

The standalone `collector` program also accepts `--use-custom-eng-control-ports`. For details on the collector options, please refer to the [Energy Collector Tool Usage Guide](../project_tools_guides/energy_collector_usage_guide.md#configuring-the-collector-program).

To use the project parser after running the collector directly, place the raw result files in `test_data/up_results/energy_test_results/<test_type>/machine_<id>` within the project directory. For details on the supported test types and filename requirements, please refer to the [Parsing Scripts Usage Guide](../performance_results/parsing_scripts_usage_guide.md#additional-information-on-energy-usage-result-parsing).

## Additional Documentation
- [Supported Energy Meters](../energy_meter_guides/energy_meter_support.md)
- [Integrating New Energy Meters](../developer_information/energy_collector_APIs/integrating_new_energy_meters.md)
- [Supported Algorithms](../supported_algorithms.md)
- [Project Tools](../developer_information/project_tools.md)
- [Comp Energy Usage Tester Tool Guide](../project_tools_guides/comp_energy_tester_usage_guide.md)
- [Energy Collector Tool Guide](../project_tools_guides/energy_collector_usage_guide.md)
