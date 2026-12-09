# Automated PQC TLS Performance Benchmarking Tool - Usage Guide <!-- omit from toc -->

## Overview <!-- omit from toc -->
This tool provides automated benchmarking for PQC-enabled TLS 1.3 handshakes and cryptographic operations within OpenSSL 4.0.3. It supports OpenSSL-native algorithms and PQC algorithms integrated into OpenSSL through the OQS-Provider library. The handshake tests evaluate PQC and Hybrid-PQC signing-algorithm/KEM pairings alongside classical signing-algorithm, key-exchange-group, and ciphersuite combinations. The OpenSSL speed tests benchmark PQC/Hybrid-PQC KEM and signature operations together with classical signature and key-exchange operations.

Tests can be conducted either on a single machine (localhost) or across two networked machines, using a physical or virtual connection. The tool records detailed performance and timing metrics for each algorithm pairing evaluated during testing.

The relevant PQC TLS Performance testing scripts can be found in the `scripts/test_scripts` directory from the project's root.

If you wish to perform TLS handshake or TLS operations energy usage testing, please refer to the [PQC Energy Usage Testing Guide](./pqc_energy_usage_testing.md) for further details.

To compare the size of the network data exchanged by one-way and mutually authenticated TLS 1.3 handshakes, refer to the separate [TLS Handshake Transmission Cost Testing Guide](./tls_handshake_transmission_cost_testing.md).

>**Notice:** Certain PQC, Hybrid-PQC, and classical algorithm combinations may produce values of `inf` for "Connections Per User Second" results in TLS handshake testing when using smaller testing windows. Please refer to the [Inf Result Value Occurrence Details](#inf-result-value-occurrence-details) section in this document for further information.

### Contents <!-- omit from toc -->
- [Supported Hardware](#supported-hardware)
- [Supported Algorithms](#supported-algorithms)
- [Preparing the Testing Environment](#preparing-the-testing-environment)
  - [Control Ports and Firewall Setup for Testing](#control-ports-and-firewall-setup-for-testing)
  - [Generating Required Certificates and Private Keys](#generating-required-certificates-and-private-keys)
- [Performing PQC TLS Performance Testing](#performing-pqc-tls-performance-testing)
  - [Testing Tool Execution](#testing-tool-execution)
  - [Testing Options](#testing-options)
  - [Single Machine Testing](#single-machine-testing)
  - [Separate Server and Client Machine Testing](#separate-server-and-client-machine-testing)
- [Outputted Results](#outputted-results)
- [Advanced Testing Customisation](#advanced-testing-customisation)
  - [Customising Testing Suite TCP Ports](#customising-testing-suite-tcp-ports)
  - [Adjusting Control Signalling](#adjusting-control-signalling)
  - [Configuring the System Performance State](#configuring-the-system-performance-state)
  - [Disabling Automatic Result Parsing](#disabling-automatic-result-parsing)
  - [Enabling Energy Usage Testing](#enabling-energy-usage-testing)
- [Inf Result Value Occurrence Details](#inf-result-value-occurrence-details)
- [Useful External Documentation](#useful-external-documentation)

## Supported Hardware
The automated testing tool is currently only supported on the following devices:

- x86 Linux Machines using a Debian-based operating system
- ARM Linux devices using a 64-bit Debian-based Operating System

## Supported Algorithms
This tool supports PQC and Hybrid-PQC algorithms available through OpenSSL 4.0.3 and the OQS-Provider, with a small number excluded because of known incompatibilities and dependency limitations. TLS handshake testing also covers a set of classical digital signature algorithms, TLS key-exchange groups, and TLS 1.3 ciphersuites. Every supported classical signing algorithm is tested with every supported key-exchange-group and ciphersuite combination. TLS speed testing covers supported PQC/Hybrid-PQC KEMs and signatures, classical RSA/EC/Ed signature algorithms, and classical ECDH/XDH key-exchange groups.

RSA-PSS is included in classical TLS handshake testing, but standard TLS speed testing does not produce separate RSA-PSS results. The underlying `openssl speed` command provides size-based RSA selectors only and uses its standard RSA/PKCS#1 v1.5 benchmark path; it does not provide an RSA-PSS selector that the test could invoke or parse as a distinct result.

The complete algorithm lists and information about exclusions are provided in the following project documentation:

[Supported Algorithms](../supported_algorithms.md)

## Preparing the Testing Environment
Before running any tests, ensure your environment is correctly configured for either single-machine or two-machine testing. This includes opening required TCP ports in your firewall and generating the necessary TLS certificates and private keys.

### Control Ports and Firewall Setup for Testing
The benchmarking tool uses several TCP ports to coordinate communication between the server and client machines and to run TLS handshake tests. This applies to both single-machine and two-machine setups, so the necessary ports must be open and accessible. For TLS handshake testing to function correctly, the system must allow communication on these ports. These requirements apply to both local (localhost) and remote configurations.

Please make sure your firewall allows traffic on the following ports:

| **Port Usage**            | **Default TCP Port** |
|---------------------------|----------------------|
| Server Control TCP Port   | 25000                |
| Client Control TCP Port   | 25001                |
| OpenSSL S_Server TCP Port | 4433                 |

The TLS testing script checks port usage using `ss`, `netstat`, or `lsof`, in that order. At least one of these tools must be available on each testing machine.

If the default TCP ports are unsuitable for your environment, please see the [Advanced Testing Customisation](#advanced-testing-customisation) section for further instructions on configuring custom TCP ports.

### Generating Required Certificates and Private Keys
To perform the TLS handshake performance tests, the server certificate and private-key files must first be generated. The generated keys and certificates will be saved to the `test_data/keys` directory in the project root. This can be done by executing the following command from within the `scripts/test_scripts` directory:

```
./tls_generate_keys.sh
```

**If you're testing across two machines, copy the entire keys directory to the second machine before proceeding.**

## Performing PQC TLS Performance Testing
Once the testing environment has been properly configured, it is now possible to begin the automated PQC TLS performance testing.

### Testing Tool Execution
To start the automated testing tool, open a terminal in the `scripts/test_scripts` directory and run the following command:

```
./pqc_tls_performance_test.sh
```

Upon executing the script, the testing tool will prompt you to enter the parameters for the test. Different setup techniques and options will be required depending on the testing scenario (single-machine/two-machine).

**It is also recommended** to refer to the Testing Options section below before beginning testing to ensure all configurations are correct.

### Testing Options
The testing tool will prompt you to enter the parameters for the test. These parameters include:

- Machine type (server or client)
- Whether TLS handshake performance results should be stored (if the machine is a client and energy usage testing is enabled)
- Whether the results should have a custom Machine-ID assigned to them (if the machine is a client and performance results are being stored)
- Duration of each TLS handshake tests (if the machine is a client) **†**
- Duration of TLS speed tests (if the machine is a client and energy usage testing is not enabled) **††**
- Number of test runs to be performed (must match on both machines)
- IP address of the other machine (use 127.0.0.1 for single-machine testing)

**†** Defines the duration (in seconds) the OpenSSL `s_time` tool will use for each handshake test window. The client will attempt as many TLS handshakes as possible for each algorithm combination during this period. 

**Note:** Using durations below 5 seconds may produce `inf` result values for some algorithm combinations. It is recommended to use higher test durations for more consistent results. See the [Inf Result Value Occurrence Details](#inf-result-value-occurrence-details) section for more information.

**††** Defines the duration (in seconds) for benchmarking individual cryptographic operations (for example, signing, key encapsulation, or key derivation) using the OpenSSL `speed` tool.

### Single Machine Testing
If running the full test locally (single-machine), perform the following steps after generating the required certificates:

#### Server Setup:
1. Run the `pqc_tls_performance_test.sh` script

2. Select server when prompted
  
3. Enter the requested test parameters

4. Use 127.0.0.1 as the IP address for the other machine

5. Once the server setup is complete, leave the terminal open and proceed to the client setup

#### Client Setup:
1. In a separate terminal session, run the `pqc_tls_performance_test.sh` script again.

2. Select client when prompted

3. Enter the requested test parameters
  
4. Use 127.0.0.1 as the IP address for the other machine

5. The test will begin, and results will be stored and processed automatically

### Separate Server and Client Machine Testing
When two machines are used for testing that are connected over a physical/virtual network, one machine will be configured as the server and the other as the client. Before starting, please ensure that both machines have the same server certificates and private keys stored in the `test_data/keys` directory.

#### Server Machine Setup:
1. On the server machine, run the `pqc_tls_performance_test.sh` script

2. Select the server and enter the test parameters when prompted

3. Use the IP address of the client machine when prompted

4. Now, begin the setup of the client machine before the testing can begin

#### Client Setup:
1. On the client machine, run the `pqc_tls_performance_test.sh` script

2. Select the client and enter the test parameters

3. Use the IP address of the server machine

4. Begin testing and allow the script to complete

## Outputted Results
After standard TLS performance testing completes, raw performance results are saved to the following directory:

`test_data/up_results/tls_performance/machine_x`

Where `machine_x` refers to the assigned Machine-ID. If no ID was specified, the default ID of 1 is used.

By default, the TLS performance testing script automatically triggers the parsing process. It passes the Machine-ID and number of test runs to the parsing tool, which processes the raw output into structured CSV files.

These parsed results are saved in:

`test_data/results/tls_performance/machine_x`

TLS speed results are separated into `pqc`, `hybrid`, and `classic` subdirectories under each machine's `speed_results` directory. Classical signature results are further separated into RSA and EC/Ed CSV files, while classical key-exchange results are separated into ECDH and XDH CSV files. Per-run CSVs and averages across all configured runs are generated for each category.

> **Note:** When using multiple machines for testing, the results will only be stored on the client machine, not the server machine.

When energy usage testing is enabled, the client asks whether to store TLS handshake performance results. If selected, the client stores the handshake results and parses them by default. Energy usage results are stored and parsed separately on the collection machine.

To skip automatic parsing and only output the raw test results, pass the `--disable-result-parsing` flag when launching the test script:

```
./pqc_tls_performance_test.sh --disable-result-parsing
```

For complete details on parsing functionality and a breakdown of the collected PQC TLS performance metrics, refer to the following documentation:

- [Parsing Performance Results Usage Guide](../performance_results/parsing_scripts_usage_guide.md)
- [Performance Metrics Guide](../performance_results/performance_metrics_guide.md)

## Advanced Testing Customisation
The TLS performance testing script supports several configuration options that allow the benchmarking process to be tailored to specific environments. These options are beneficial when operating in restricted networks, virtualised environments, or when precise control over test behaviour is required.

Supported customisation features include:

- TCP port configuration 
- Control Signal Behaviour
- System Performance State Configuration
- Disabling Automatic Result Parsing
- Enabling Energy Usage Testing

### Customising Testing Suite TCP Ports
If the default TCP ports are incompatible with the testing environment, custom ports can be specified at runtime using the following flags. Port values must fall within the range 1024–65535.

| **Flag**                       | **Description**                            |
|--------------------------------|--------------------------------------------|
| `--server-control-port=<PORT>` | Set the server control port   (1024-65535) |
| `--client-control-port=<PORT>` | Set the client control port   (1024-65535) |
| `--s-server-port=<PORT>`       | Set the OpenSSL S_Server port (1024-65535) |

**When using custom TCP ports**, please ensure the same values are provided to both the server and client instances. Otherwise, the testing will fail.

If the TLS port is unavailable when the server starts OpenSSL, or if OpenSSL exits before listening on that port, the server reports an error and exits. If the client is still waiting for the server, press Ctrl+C in the client terminal to cancel the test.

### Adjusting Control Signalling
By default, the tool uses a 0.25 second delay when sending control signals between the server and client instances. This is to avoid timing issues during the control signal exchange, which can cause testing to fail.

If the default delay is unsuitable for your environment, you can either set a custom delay or disable it entirely:

| **Flag**                      | **Description**                                          |
|-------------------------------|----------------------------------------------------------|
| `--control-sleep-time=<TIME>` | Set the control sleep time in seconds (integer or float) |
| `--disable-control-sleep`     | Disable the control signal sleep time                    |

**Please note** that the `--control-sleep-time` flag cannot be used with the `--disable-control-sleep` flag.

### Configuring the System Performance State
By default, standard TLS performance testing uses the current system performance settings. To set the CPU governor to `performance` and pin the tests to a target CPU core, run the following command.

```
./pqc_tls_performance_test.sh --configure-system-state
```

To manually choose which CPU governor and core are used for testing, pass both the following flags.

```
./pqc_tls_performance_test.sh --configure-system-state --use-custom-sys-state
```

These flags apply to the instance that receives them. The server pins its TLS handshake tests to the target CPU core. The client pins both its TLS handshake and OpenSSL speed tests to its target CPU core.

If configuration fails and you choose to continue, the script restores any governor settings it saved and selects the default target CPU core.

When testing on a single machine, begin with the server as described in [Single Machine Testing](#single-machine-testing). If the server holds the CPU governor lock, select yes when prompted on the client to continue with CPU core selection only. The server may restore the governor while the client is still running. If both instances in the same project directory select the same core, the second instance selects an available alternative or asks whether to continue on the shared core.

The script also offers CPU core selection only if a saved governor backup remains from an earlier run. For details on recovering the backup, see [Restoring Saved CPU Governor Settings](../developer_information/project_scripts.md#restoring-saved-cpu-governor-settings).

### Disabling Automatic Result Parsing
The performance testing script triggers automatic result parsing upon test completion. This behaviour can be disabled by passing the following flag at runtime:

```
./pqc_tls_performance_test.sh --disable-result-parsing
```

Disabling automatic parsing may be appropriate in scenarios such as:

- Collecting raw outputs for batch processing at a later stage

- Running tests in low-resource environments

### Enabling Energy Usage Testing
The TLS performance testing script can be configured to collect energy usage metrics during testing. Passing `--enable-energy-testing` when launching the script on the client machine also enables system performance state configuration. Please refer to the [PQC Energy Usage Testing Guide](./pqc_energy_usage_testing.md) for further details on performing TLS handshake energy usage testing.

For client-only energy usage measurements, run the TLS client and server on separate machines. Use the loopback interface if you want the readings to include both workloads on the same machine.

The TLS handshake energy usage testing functionality can be enabled by passing the following flag when launching the testing script on the client machine:

```
./pqc_tls_performance_test.sh --enable-energy-testing
```

When energy usage testing is enabled, the client machine will gather a baseline measurement for **60 seconds** before beginning the TLS handshake tests. This duration can be configured by passing `--energy-baseline-duration=<TIME>` alongside `--enable-energy-testing` when calling the client machine script. The specified duration must be a positive whole number of seconds. The script will report an error if the baseline duration flag is passed without energy usage testing being enabled.

An example of using this flag to gather a baseline measurement for 120 seconds is as follows:

```bash
./pqc_tls_performance_test.sh --enable-energy-testing --energy-baseline-duration=120
```

The time the client machine waits for control replies from the energy collector can be configured by passing `--custom-energy-control-reply-timeout=<MS>` alongside `--enable-energy-testing`. For the default value and examples of using this flag, please refer to [Collector Reply Timeout](./pqc_energy_usage_testing.md#collector-reply-timeout).

During client configuration, the script asks whether the TLS handshake performance results should also be written to the client machine. Selecting no collects only the energy usage results on the collection machine. Selecting yes additionally stores and parses the handshake performance results on the client; TLS speed testing and parsing remain disabled. When saving results, the client holds them in memory and writes and flushes the results file between measurements. Energy testing requires a writeable tmpfs mount at `/dev/shm` to store OpenSSL `s_time` error output for checking after each measurement. Under memory pressure, disk-backed swap can still cause disk I/O during a measurement.

## Inf Result Value Occurrence Details
Certain PQC, Hybrid-PQC, and classical algorithm combinations may produce `inf` values for the **"Connections Per User Second"** metric during TLS handshake testing when using shorter test durations (typically below 5 seconds).

PQC-LEO includes safeguards to:

- warn users when a selected test duration may produce `inf` values
- exclude rows containing `inf` from average calculations while tracking the number of valid runs used

For each algorithm combination, session ID first-use and reuse results are handled independently. If no valid runs remain, `N/A` is used for the averaged metrics and the number of runs used is recorded as 0.

It is recommended to use TLS handshake test durations of **5 seconds or greater** to minimise the likelihood of `inf` values occurring. However, this does not guarantee that all runs can be used in average calculations.

For a detailed explanation of this behaviour and how it is handled, please refer to:

- [Inf Result Value Occurrence Details](../performance_results/tls_handshake_inf_result_handling.md)

## Useful External Documentation
- [OpenSSL(4.0.3) Release](https://github.com/openssl/openssl/releases/tag/openssl-4.0.3)
- [OpenSSL(4.0.3) Documentation](https://docs.openssl.org/4.0/)
- [OQS-Provider Webpage](https://openquantumsafe.org/applications/tls.html#oqs-openssl-provider)
- [OQS-Provider GitHub Page](https://github.com/open-quantum-safe/oqs-provider)
- [Latest OQS-Provider Release Notes](https://github.com/open-quantum-safe/oqs-provider/blob/main/RELEASE.md)
- [OQS Benchmarking Webpage](https://openquantumsafe.org/benchmarking/)
