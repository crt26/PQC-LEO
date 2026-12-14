# Energy Collector Tool Usage Guide <!-- omit from toc -->

## Overview <!-- omit from toc -->
This document provides a comprehensive guide to the energy usage collector tools included within PQC-LEO. It covers the components that make up the tools, their build requirements, and how to configure and use the `collector` and `control_sender` programs to coordinate tests, collect energy meter readings, and store the resulting data. Although these tools primarily support PQC-LEO's energy usage testing scripts, they can also be used independently for other energy measurement scenarios.

If you prefer to use the automated energy usage testing scripts provided by PQC-LEO, please refer to the [Automated PQC Energy Usage Testing Guide](../testing_tools_usage/pqc_energy_usage_testing.md) for information on setting up the testing environment and running the supplied automation scripts.

This guide focuses on using the supplied programs. For developer information on the underlying APIs and integrating additional energy meter support, please refer to the following guides:

- [Controller API Guide](../developer_information/energy_collector_APIs/controller_api_guide.md)
- [Meter API Guide](../developer_information/energy_collector_APIs/meter_api_guide.md)
- [Integrating New Energy Meters](../developer_information/energy_collector_APIs/integrating_new_energy_meters.md)

### Contents <!-- omit from toc -->
- [Tool Description](#tool-description)
- [Building the Energy Usage Collector Tools](#building-the-energy-usage-collector-tools)
- [Collector Program Usage](#collector-program-usage)
  - [Program Overview](#program-overview)
  - [Running the Collector Program](#running-the-collector-program)
  - [Configuring the Collector Program](#configuring-the-collector-program)
  - [Collector Program Testing Process](#collector-program-testing-process)
  - [Results Output](#results-output)
- [Control Sender Program Usage](#control-sender-program-usage)
  - [Program Overview](#program-overview-1)
  - [Running the Control Sender Program](#running-the-control-sender-program)
  - [Control Sender Program Command Line Arguments](#control-sender-program-command-line-arguments)

## Tool Description
The energy usage collector tools provide the necessary tools to perform energy usage testing for a variety of different testing scenarios. While the primary purpose of the tool is to perform energy usage testing for the various PQC algorithms supported by the PQC-LEO framework, it can be used to perform energy usage testing for any arbitrary testing scenario by utilising the controller and meter API functions included within the tool to coordinate the energy usage testing process and collect the results.

The energy usage collector tools are currently **only supported on Linux systems**. Future development will include support for other operating systems.

Whilst PQC-LEO provides automation scripts to utilise the energy usage collector tools for performing energy usage testing, the tools can also be used independently of the provided automation scripts to perform energy usage testing for any arbitrary testing scenario.

The energy usage collector tools consist of the following components:
- Energy Meter API
- Test Controller API
- Test orchestration scripts

#### Energy Meter API:
The energy meter API provides an abstraction layer for interacting with the various supported energy meters within the PQC-LEO framework. It provides a common set of functions for interacting with the energy meters, regardless of the specific meter being used. This allows for a consistent interface for collecting energy usage data across different testing scenarios and different energy meters. Its source files fall under the `_meter_interfaces` directory which includes the main meter API source files alongside the various source files for the specific meter implementations.

For detailed information on the energy meter API functions, please refer to the [Meter API Guide](../developer_information/energy_collector_APIs/meter_api_guide.md) for detailed information on the meter API functions and their usage.

For information on the supported energy meters within the PQC-LEO framework, please refer to the [Supported Energy Meters](../energy_meter_guides/energy_meter_support.md) document for detailed information on the supported energy meters and their respective functionality. Furthermore, if you wish to integrate a new energy meter into the PQC-LEO framework, please refer to the [Integrating New Energy Meters](../developer_information/energy_collector_APIs/integrating_new_energy_meters.md) document for detailed information on how to integrate a new energy meter into the PQC-LEO framework.

#### Test Controller API:
The test controller API provides a set of functions for sending and receiving control messages to coordinate the energy usage testing process. It provides functions for sending messages to signal the start and stop of tests, which include the necessary metadata to identify the test parameters for the energy usage data being collected. This facilitates the coordination between the collector device, which is responsible for using the meter API to poll the energy meter for data and the testing device, which is responsible for executing the tests and sending the necessary control messages to signal the start and stop of tests.

The flexibility provided by the test controller API allows for it to be used in a variety of different testing scenarios, as it can be used to coordinate any arbitrary testing process by sending the necessary control messages at the appropriate times during the testing process.

For detailed information on the test controller API functions, please refer to the [Controller API Guide](../developer_information/energy_collector_APIs/controller_api_guide.md) for detailed information on the controller API functions and their usage.

#### Test Orchestration Scripts:
The test orchestration scripts are a set of scripts that utilise the meter API and controller API to perform energy usage testing for various different testing scenarios. These scripts provide the necessary logic to collect the energy usage data for the specific testing scenario, and to coordinate the testing process by sending the necessary control messages at the appropriate times during the testing process.

The energy usage collector tools currently include the following test orchestration programs:

- collector
- control_sender

## Building the Energy Usage Collector Tools
The energy usage collector tools are built by default when energy usage testing is enabled in the PQC-LEO setup script. However, if you wish to setup the tools independently of the setup script, you can build the tools manually from the `tools/energy_collector` directory.

Unlike the computational energy usage testing tool, the energy usage collector tools do not rely on any other components of the PQC-LEO framework to be built, with the exception of a path to an OpenSSL installation.

The energy usage collector tools rely on the following libraries:

- OpenSSL Version 3.3.0 or higher
- libserialport (`libserialport-dev`)

The tools can be built by running the makefile located in the `tools/energy_collector` directory. The main makefile in `tools` builds both energy tools and also requires Liboqs. Both makefiles use the system OpenSSL by default; see [OpenSSL Compatibility for Energy Tools](../developer_information/project_dependencies.md#openssl-compatibility-for-energy-tools) for the requirements.

To build with the system's OpenSSL installation, you can run the following command from the PQC-LEO project root directory:

```bash
cd tools/energy_collector
make
```

To specify a custom OpenSSL installation path, you can run the following command from the PQC-LEO project root directory:

```bash
cd tools/energy_collector
make OPENSSL_PATH=/path/to/openssl
```

Use an absolute path for `OPENSSL_PATH`; for the PQC-LEO build, this is the project's `lib/openssl_4.0.3` directory.

The compiled binaries will then be located in the `tools/energy_collector/build/bin` directory.

In addition to the compiled tools, the build process will create library object files for the meter API and controller API, which can be found in the `tools/energy_collector/build/lib` directory. These library object files can be used to link against when using the APIs provided by the energy usage collector tools in external tools, such as the computational energy usage testing tool.

Before running `collector` or `control_sender` manually with the project or custom OpenSSL, add its library directory to `LD_LIBRARY_PATH` in the same shell:

```bash
export LD_LIBRARY_PATH="/path/to/openssl/lib64${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
```

Replace `/path/to/openssl` with the selected installation's absolute path. Use `lib` instead of `lib64` if `libcrypto.so` is only present there. The automated `energy_metric_collector.sh` script configures this path for the project build automatically.

## Collector Program Usage

### Program Overview
The `collector` program is a test orchestration script that utilises the meter API and controller API to perform energy usage testing for various different testing scenarios. This program is run on the designated collector machine, which is responsible for collecting the energy usage data using the meter API and coordinating the testing process by receiving the necessary control messages from the testing machine using the controller API. This program can be run in isolation, but an `energy_metric_collector.sh` script is included with PQC-LEO that provides an easy to use interface for automating energy usage testing using the `collector` program.

### Running the Collector Program
This program is primarily designed to work with the supported energy meters and the control_sender test orchestration program included within the energy usage collector tools. When running the script manually, first please refer to the specific documentation for the energy meter you are using to setup the energy meter and collection machine appropriately. This information can be found in the [Supported Energy Meters](../energy_meter_guides/energy_meter_support.md) document for detailed information on the supported energy meters and their respective functionality. Furthermore, if you wish to integrate a new energy meter into the PQC-LEO framework, please refer to the [Integrating New Energy Meters](../developer_information/energy_collector_APIs/integrating_new_energy_meters.md) document for detailed information on how to integrate a new energy meter into the PQC-LEO framework.

The account used to run the `collector` program must have permission to access the energy meter on the collection machine. The required setup depends on the selected meter and its connection method. For details, please refer to [Setting up the Energy Meter for Data Collection](../testing_tools_usage/pqc_energy_usage_testing.md#setting-up-the-energy-meter-for-data-collection).

Once the collection environment is setup, you can run the `collector` program by running the following command from wherever the compiled binaries are located:

```bash
./collector
```

### Configuring the Collector Program
Once started, the program will then prompt the user to configure the collection parameters, which include the following:

- The control signalling method to be used (serial or network)
- Configuration of the selected control signalling method
- The energy meter type to use for collection
- The serial port to be used for communicating with the energy meter
- The directory to store the collected energy usage data

The available energy meter options are generated from the collector's supported meter mapping and shown as numbered entries during setup. The selected option is then mapped to the corresponding internal meter backend type used by the Meter API.

The program also allows for some of these parameters to be configured by passing command line arguments when launching the program. This is primarily useful when the program is being launched by the provided `energy_metric_collector.sh` script, but can also be used when launching the program manually. The accepted command line arguments are as follows:

| **Argument Shorthand** | **Argument Longhand**            | **Functionality**                                                                            |
|------------------------|----------------------------------|----------------------------------------------------------------------------------------------|
| `-d`                   | `--results-dir`                  | Specify the directory to store results in (if not provided, will prompt for it during setup) |
| `-s`                   | `--skip-welcome-message`         | Skip the welcome message on startup (useful for automated calling of the script)             |
| `-c`                   | `--use-custom-eng-control-ports` | Use custom network control ports for energy testing control signalling                       |
| `-h`                   | `--help`                         | Display the help message                                                                     |

When using `-d` to specify a results directory, ensure that it is on a filesystem that supports hard links. See [Compatible Hardware and Operating Systems](../../README.md#compatible-hardware-and-operating-systems).

### Collector Program Testing Process
Once configured, the collector program will wait for incoming control messages from the testing machine.

- `GETREADY` - The testing machine sends this message with the test type, algorithm metadata, run number, and polling interval before the test begins. The collector program displays the received message, creates a temporary `.incomplete` file, and polls the energy meter to establish the time, mWh, and mAh baselines. The collector program then enables periodic polling and sends `READY` to indicate that the test can begin.

- `STOP` - The testing machine sends this message after the current test completes. The collector program will finish any poll in progress, take a final reading and close the temporary file. It then saves the measurement under its final `.txt` filename and sends `SAVED`, which informs the testing machine that it can now request the next measurement.

- `END` - The testing machine sends this message after all measurements have been saved. The collector will end the collection session successfully if no collection error has occurred. If a measurement is still open when the message is received, the collector will discard that measurement and exit with an error as a `STOP` message should have been sent first.

- `ABORT` - The testing machine sends this message when the collection session needs to be cancelled. The collector will discard any open measurement, keep the previously saved result files, and exit with an error.

If the collector fails to process a `GETREADY` or `STOP` message, it will send `ERROR` and end the collection session. If polling fails during a test, the collector will discard the current measurement and report the failure when it receives the next `STOP` or `GETREADY` message. The testing machine sends `END` and `ABORT` without waiting for a reply. If the collector exits with an error, the collection script will skip automatic result parsing.

When using serial control signalling, the collector program clears queued input before it starts listening. The testing machine also clears queued replies immediately before sending each `GETREADY` message. Start sending control messages once the collector displays that it is waiting for its first connection.

These messages are handled automatically by the `control_sender` program. For details on the message format when sending them directly, please refer to the [Controller API Guide](../developer_information/energy_collector_APIs/controller_api_guide.md#control_handler-function).

### Results Output
Results from the testing process will be stored in the specified results directory, with each measurement having its own result file. The result filename includes the test parameters using the format `<test_type>_<test_algs>_<run_num>.txt`. Each measurement must use a unique combination of these values. If the result file already exists, `GETREADY` will fail and the collector will preserve the saved file. If the file is created during the measurement, `STOP` will fail and the collector will preserve the existing file.

A forced stop can leave a `.incomplete` file in the results directory. The parser skips these files. The `.incomplete` suffix adds 11 bytes to the filename, so the final `.txt` filename can be up to 244 bytes on filesystems with a 255-byte filename limit.

## Control Sender Program Usage

### Program Overview
The `control_sender` program is a test orchestration program that utilises the controller API to send control messages to a target collector machine. This program is intended to provide a flexible tool for sending control messages to target collector machine, allowing for it to be used in a variety of different testing scenarios outside of the provided energy usage testing scripts through the use of various command line arguments to specify the control message parameters and the target collector machine. The program can be used to send control messages to signal the start and stop of tests, which include the necessary metadata to identify the test parameters for the energy usage data being collected.

### Running the Control Sender Program
This program is primarily designed to work with the `collector` test orchestration program included within the energy usage collector tools. The `control_sender` program works by passing all the relevant command line arguments when calling it, which specify the following:

- Which control signal method to be used
- The configuration parameters for the selected control signal method
- The type of control message to be sent (`GETREADY`, `STOP`, `END`, or `ABORT`)
- The test parameters to be included in the control messages being sent
- Any additional configuration parameters

Further details on this can be found in the next section.

The example below shows how to call `control_sender` to send `GETREADY` and wait for the collector to reply `READY`.

```bash
./control_sender -s \
  -T "tls_operations_sig_verify" \
  -A "ML-DSA-44" \
  -R "1" \
  -P "100" \
  -m "serial" \
  -S "/dev/ttyUSB0"
```

Once the command has completed successfully, the test can be performed. After the test finishes, call `control_sender` with `--stop-test` and the same control signalling parameters to save the measurement. Use `--end-testing` once the final measurement has been saved. If testing fails or is stopped manually, use `--abort-testing` with the same control signalling parameters to cancel the collection session.

### Control Sender Program Command Line Arguments
The `control_sender` program accepts the following command line arguments, which configure how the program behaves and what control messages it sends to the target collector machine:

| **Argument Shorthand** | **Argument Longhand**                   | **Functionality**                                                                                                 |
|------------------------|-----------------------------------------|-------------------------------------------------------------------------------------------------------------------|
| `-s`                   | `--start-test`                          | Send `GETREADY` and wait for `READY`.                                                                             |
| `-t`                   | `--stop-test`                           | Send `STOP` and wait for `SAVED`.                                                                                 |
| `-e`                   | `--end-testing`                         | End the session after the last measurement is saved.                                                              |
| `-a`                   | `--abort-testing`                       | Abort the collection session.                                                                                     |
| `-T`                   | `--test-type=<type>`                    | Specify the test type.                                                                                            |
| `-A`                   | `--test-algs=<algs>`                    | Specify the algorithm metadata. TLS handshakes use `sig@kem` or `sig@group@ciphersuite`.                          |
| `-R`                   | `--run-num=<number>`                    | Specify the run number (positive integer).                                                                        |
| `-P`                   | `--polling-rate=<rate>`                 | Set the polling interval in milliseconds. Use `0` to poll without a delay.                                        |
| `-m`                   | `--controller-method=<serial\|network>` | Select serial or network control signalling.                                                                      |
| `-S`                   | `--serial-port=<port>`                  | Specify the serial control port.                                                                                  |
| `-L`                   | `--local-ip=<ip>`                       | Specify the local IP address for network communication.                                                           |
| `-H`                   | `--remote-ip=<ip>`                      | Specify the remote IP address for network communication.                                                          |
| `-l`                   | `--custom-local-port=<port>`            | Specify the local UDP port (default: 26001).                                                                      |
| `-r`                   | `--custom-remote-port=<port>`           | Specify the remote UDP port (default: 26000).                                                                     |
| `-w`                   | `--custom-control-reply-timeout=<ms>`   | Set how long the tester waits for control replies from the collector (default: 30000 ms, `0` waits indefinitely). |
| `-h`                   | `--help`                                | Display the help message.                                                                                         |

When using `--start-test`, specify the test type, algorithm metadata, and run number. The default polling interval is `0`. The reply timeout applies to `READY` and `SAVED` when using either serial or network control signalling. The specified timeout must be a whole number from `0` to `2147483647` milliseconds.

For TLS handshake energy collection, quote the `--test-algs` value and use one of the following formats:

- PQC/Hybrid-PQC: `"signing-alg@kem-alg"`
- Classical: `"signing-alg@key-exchange-group@ciphersuite"`

The collector preserves this metadata in the result filename so the energy parsing script can distinguish PQC/Hybrid-PQC results from classical results and populate the appropriate CSV columns.

For all other testing types, the `--test-algs` value can be any string that represents the algorithm being tested.
