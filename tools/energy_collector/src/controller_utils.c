/*
Copyright (c) 2023-2026 Callum Turino
SPDX-License-Identifier: MIT

This script implements shared controller utility functions for the PQC-LEO 
energy testing functionality. It provides user input reading, serial port discovery and selection, 
control message tokenisation, GETREADY payload extraction/validation, and a control
handler that sends and receives messages using the configured controller backend.
*/

#include <limits.h>
#include "controller_utils.h"

//-------------------------------------------------------------------------------------------------------------------------------
int read_input_line(char *input, size_t input_size) {
    /*  Helper function for reading a line of user input from stdin into the provided buffer and removing the trailing newline.
        If the line is too long for the buffer, the rest of the line is discarded so it is not read as the next input. It returns
        0 on success, 1 if the input was too long, or -1 if no input could be read. */

    // Read the line of input and return an error if no input could be read
    if (fgets(input, (int)input_size, stdin) == NULL) {
        return -1;
    }

    // Check if the line continues past the end of the buffer
    if (strchr(input, '\n') == NULL && !feof(stdin)) {

        // Read the next character, returning success if the line ended exactly at the end of the buffer
        int next_char = getchar();
        if (next_char == '\n' || next_char == EOF) {
            return 0;
        }

        // Read and discard the remaining characters up to the end of the line
        while (next_char != '\n' && next_char != EOF) {
            next_char = getchar();
        }

        return 1;

    }

    // Remove the trailing newline character
    input[strcspn(input, "\n")] = '\0';

    return 0;

}

//-------------------------------------------------------------------------------------------------------------------------------
char* list_serial_ports() {
    /*  Helper function for listing the available serial ports that can be used for communication. The function will prompt the user
        to select which port to use for communication. This will then return a char array containing the selected port name. */

    // Query the system for the list of available serial ports
    struct sp_port **port_list;
    enum sp_return rc = sp_list_ports(&port_list);

    // Ensure the port query completed successfully
    if (rc != SP_OK) {
        fprintf(stderr, "[ERROR] - Failed to list serial ports (code: %d).\n", rc);
        return NULL;
    }

    // Ensure that ports were found
    if (port_list == NULL || port_list[0] == NULL) {
        printf("[WARNING] - No serial ports found.\n");
        if (port_list != NULL) {
            sp_free_port_list(port_list);
        }
        return NULL;
    }

    // Print the available serial ports and count the total number of ports
    int port_count = 0;
    printf("Available serial ports:\n");
    for (int i = 0; port_list[i] != NULL; i++) {

        // Get the port name and description
        const char *port_name = sp_get_port_name(port_list[i]);
        const char *port_desc = sp_get_port_description(port_list[i]);

        // Print the port information
        printf("%d: %s - %s\n", i + 1, port_name, port_desc);

        // Add port to the port count var
        port_count++;

    }

    // Declare the input buffer
    char input[16];

    // Prompt the user for a port selection until a valid input is received
    while (1) {

        // Ask the user for port selection and store the input
        printf("Port selection: ");
        int input_status = read_input_line(input, sizeof(input));

        // Ensure that the input was read successfully
        if (input_status == -1) {
            fprintf(stderr, "[ERROR] - Failed to read port selection input.\n");
            sp_free_port_list(port_list);
            return NULL;
        }

        // Treat input that was too long as an invalid selection
        if (input_status == 1) {
            printf("Invalid selection. Please enter a number between 1 and %d.\n", port_count);
            continue;
        }

        // Convert the user input to an integer and skip any trailing whitespace
        char *selection_end_ptr;
        long selection = strtol(input, &selection_end_ptr, 10);
        selection_end_ptr += strspn(selection_end_ptr, " \t\r\n\v\f");

        // Ensure the entire input is a selection number within the range of available ports
        if (*selection_end_ptr == '\0' && selection > 0 && selection <= port_count) {

            // Store the selected port name
            const char *chosen_port = sp_get_port_name(port_list[selection - 1]);

            // Allocate memory for the selected port name
            char *selected_port_name = malloc(strlen(chosen_port) + 1);
            if (!selected_port_name) {
                fprintf(stderr, "Memory allocation failed.\n");
                exit(EXIT_FAILURE);
            }

            // Copy the selected port name into the allocated memory
            strcpy(selected_port_name, chosen_port);
            
            // Exit the loop
            sp_free_port_list(port_list);
            return selected_port_name;

        } 
        else {
            printf("Invalid selection. Please enter a number between 1 and %d.\n", port_count);

        }

    }

}

//------------------------------------------------------------------------------------------------------------------------------ 
int get_ip_address(char *ip_address, size_t ip_address_len) {
    /*  Helper function for prompting the user for an IP address and validating it. Once the input is validated, it is stored
        in the provided buffer. It returns 0 on success or -1 if the input could not be read. */

    // Prompt the user for the IP address until a valid value is provided
    while (1) {

        // Prompt the user for the IP address and store it
        char input[256];
        printf("Enter the IP address to use: ");
        int input_status = read_input_line(input, sizeof(input));

        // Return an error if the input could not be read
        if (input_status == -1) {
            fprintf(stderr, "[ERROR] - Failed to read the IP address input.\n");
            return -1;
        }

        // Validate the IP address format if the whole input was read
        struct in_addr parsed_address;
        if (input_status == 0 && inet_pton(AF_INET, input, &parsed_address) == 1) {

            // Copy the validated IP address to the output buffer and return
            strncpy(ip_address, input, ip_address_len - 1);
            ip_address[ip_address_len - 1] = '\0';
            return 0;

        }

        // Output that the IP is invalid and re-prompt
        printf("[WARNING] - Invalid IP address. Please enter a valid IPv4 address (e.g. 192.168.1.1).\n");

    }

}

//------------------------------------------------------------------------------------------------------------------------------ 
int check_port_availability(int port_number, const char *protocol_name) {
    /*  Helper function for checking whether the requested control port is available on the system for use. A successful check 
        will return 0, otherwise -1 with an appropriate error message being outputted. */

    // Determine which socket type to use for the port availability check based on the specified protocol
    int socket_type;
    if (strcmp(protocol_name, "TCP") == 0) {
        socket_type = SOCK_STREAM;
    }
    else if (strcmp(protocol_name, "UDP") == 0) {
        socket_type = SOCK_DGRAM;
    }
    else {
        fprintf(stderr, "[ERROR] - Invalid protocol type specified for port availability check. Must be 'TCP' or 'UDP'.\n");
        return -1;
    }

    // Open the test socket so the port can be tested by attempting to bind it
    int socket_fd = socket(AF_INET, socket_type, 0);
    if (socket_fd < 0) {
        fprintf(stderr, "[ERROR] - Failed to open test socket for port availability check: %s\n", strerror(errno));
        return -1;
    }

    // Prepare the test socket address for the requested port
    struct sockaddr_in socket_address;
    memset(&socket_address, 0, sizeof(socket_address));
    socket_address.sin_family = AF_INET;
    socket_address.sin_addr.s_addr = htonl(INADDR_ANY);
    socket_address.sin_port = htons((uint16_t)port_number);

    // Attempt to bind the socket to the requested port to see if it is available for use
    if (bind(socket_fd, (struct sockaddr *)&socket_address, sizeof(socket_address)) < 0) {

        // Store the error code and close the socket
        int error_code = errno;
        close(socket_fd);

        // Determine the reason for the bind failure and output the appropriate message to the terminal
        if (error_code == EADDRINUSE) {
            printf("[WARNING] - Port %d is already in use. Please choose a different port.\n", port_number);
            return -1;
        }
        else if (error_code == EACCES) {
            printf("[WARNING] - Port %d is privileged and cannot be used. Please choose a different port above 1024.\n", port_number);
            return -1;
        }
        else {
            fprintf(stderr, "[ERROR] - Failed to bind test socket for port availability check on port %d: %s\n", port_number, strerror(error_code));
            return -1;
        }

    }

    // Port is available, close the socket and return success
    close(socket_fd);
    return 0;

}

//------------------------------------------------------------------------------------------------------------------------------ 
void get_port_number(int *port_number) {
    /*  Helper function for prompting the user to enter a network port number and validating it. */

    // Prompt the user until a valid port number is provided
    while(1) {

        // Output the prompt and read the port number
        printf("Enter the desired control port number to use: ");
        char input[16];
        int input_status = read_input_line(input, sizeof(input));

        // Ensure that the input was read successfully
        if (input_status == -1) {
            fprintf(stderr, "[ERROR] - Failed to read the control port number.\n");
            exit(EXIT_FAILURE);
        }

        // Parse the port number and skip any trailing whitespace
        char *port_number_end_ptr;
        long captured_port_num = strtol(input, &port_number_end_ptr, 10);
        port_number_end_ptr += strspn(port_number_end_ptr, " \t\r\n\v\f");

        // Ensure the entire input contains a port number in the valid range
        if (input_status != 0 || *port_number_end_ptr != '\0' || captured_port_num < 1 || captured_port_num > 65535) {
            printf("[WARNING] - Invalid port number. Please enter a valid port number between 1 and 65535.\n");
            continue;
        }
        else {
            *port_number = (int)captured_port_num;
            break;
        }

    }

}

//-------------------------------------------------------------------------------------------------------------------------------
int parse_control_reply_timeout(const char *argument, int *timeout_ms) {
    /*  Helper function for validating a reply timeout value supplied on the command line and storing it in milliseconds. */

    // Convert the supplied value to an integer and record where conversion stops
    char *timeout_end_ptr;
    errno = 0;
    long captured_timeout = strtol(argument, &timeout_end_ptr, 10);

    // Ensure that the entire value was parsed and fits the controller receive argument
    if (timeout_end_ptr == argument || *timeout_end_ptr != '\0' || errno == ERANGE ||
        captured_timeout < 0 || captured_timeout > INT_MAX) {
        fprintf(stderr, "[ERROR] - Control reply timeout must be an integer between 0 and %d milliseconds.\n", INT_MAX);
        return -1;
    }

    // Store the validated timeout, using the disabled value if the caller supplied 0
    if (captured_timeout == 0) {
        *timeout_ms = CONTROL_REPLY_TIMEOUT_DISABLED;
    }
    else {
        *timeout_ms = (int)captured_timeout;
    }

    return 0;

}

//-------------------------------------------------------------------------------------------------------------------------------
static void free_message_elements(char **message_elements, size_t element_count) {
    /*  Internal helper function for freeing the message elements allocated before a parsing failure. */

    // Free each allocated element and reset its pointer
    for (size_t i = 0; i < element_count; i++) {
        free(message_elements[i]);
        message_elements[i] = NULL;
    }

}

//-------------------------------------------------------------------------------------------------------------------------------
int message_parser(char *message, char *command, char **message_elements, size_t message_elements_size) {
    /*  Function for parsing a provided message from the control port. It will extract any parameters from the message and store 
        them in the provided message_elements array. Primarily used for extracting the testing parameters from the GETREADY 
        message, it may be used for other message types given it follows the correct formatting. */

    // Ensure that the message is not empty
    if (message == NULL || message[0] == '\0') {
        fprintf(stderr, "[ERROR] - The passed message is empty\n");
        return -1;
    }

    // Calculate the number of elements that can be stored
    size_t max_elements = message_elements_size / sizeof(message_elements[0]);

    // Declare the token buffer and token index
    char *token;
    size_t token_index = 0;

    // Get the first element of the message and ensure it matches the expected command
    token = strtok(message, ":");
    if (token == NULL || strcmp(token, command) != 0) {
        fprintf(stderr, "[ERROR] - Invalid message format, expected '%c' as command but got '%s'.\n", *command, token);
        return -1;
    }

    // Loop through the rest of the message and extract the elements
    while ((token = strtok(NULL, ":")) != NULL) {

        // Ensure that the max number of elements has not been exceeded
        if (token_index >= max_elements) {
            fprintf(stderr, "[ERROR] - Too many message elements, max allowed is %zu\n", max_elements);
            free_message_elements(message_elements, token_index);
            return -1;
        }

        // Allocate the memory for the message element
        message_elements[token_index] = malloc(strlen(token) + 1);

        // Ensure that the memory allocation was successful
        if (message_elements[token_index] == NULL) {
            fprintf(stderr, "[ERROR] - Memory allocation failed for message element %zu\n", token_index);
            free_message_elements(message_elements, token_index);
            return -1;
        }

        // Copy the token into the current message element
        strcpy(message_elements[token_index], token);
        token_index++;

    }

    return 0;

}

//-------------------------------------------------------------------------------------------------------------------------------
int get_ready_formatter(TestParams *test_params, char *get_ready_message, size_t message_size) {
    /*  Helper function for formatting the GETREADY message to be sent to the collector machine. It will format the message with
        the test parameters and return it in the provided buffer. */

    // Extract the test parameters from the TestParams struct and format the GETREADY message
    int ret = snprintf(
        get_ready_message, message_size, "GETREADY:%s:%s:%d:%f\n",
        test_params->test_type, 
        test_params->test_algs, 
        test_params->run_num, 
        test_params->polling_rate
    );

    // Determine if the message was formatted successfully
    if (ret < 0 || (size_t)ret >= message_size) {
        return -1;
    }

    return 0;

}

//-------------------------------------------------------------------------------------------------------------------------------
static int message_handler(TestController *test_controller, char *control_message, const char *expected_reply) {
    /*  Helper function for sending a control message to the collector and waiting for its reply using the configured timeout.
        It returns 0 if the reply matches the expected response or -1 if the exchange fails. */

    // Get the configured reply timeout from the initialized controller
    int control_reply_timeout_ms = test_controller->control_reply_timeout_ms;

    // Select the default or indefinite wait value for controller_receive()
    if (control_reply_timeout_ms == CONTROL_REPLY_TIMEOUT_DISABLED) {
        control_reply_timeout_ms = 0;
    }
    else if (control_reply_timeout_ms <= 0) {
        control_reply_timeout_ms = DEFAULT_CONTROL_REPLY_TIMEOUT_MS;
    }

    // Define a buffer to store the received reply from the collector
    char received_reply[256];

    // Send the control message to the collector machine
    if (controller_send(test_controller, control_message) != 0) {
        fprintf(stderr, "[ERROR] - Failed to send the %s command.\n", control_message);
        return -1;
    }

    // Wait for the collector's reply using the configured timeout
    if (controller_receive(test_controller, received_reply, sizeof(received_reply), control_reply_timeout_ms) != 0) {
        fprintf(stderr, "[ERROR] - Failed to receive %s from the energy collector.\n", expected_reply);
        return -1;
    }

    // If the message received was the ERROR flag, output a specific line to the terminal
    if (strcmp(received_reply, "ERROR") == 0) {
        fprintf(stderr, "[ERROR] - The collector reported a failed measurement command.\n");
        return -1;
    }

    // Ensure that the received message was the one that was expected
    if (strcmp(received_reply, expected_reply) != 0) {
        fprintf(stderr, "[ERROR] - Expected %s from the energy collector, received %s.\n", expected_reply, received_reply);
        return -1;
    }

    return 0;

}

//-------------------------------------------------------------------------------------------------------------------------------
int control_handler(TestController *test_controller, TestParams *test_params) {
    /*  Function for handling the control actions based on the control type specified in the TestParams struct. It will send the
        appropriate command to the collector machine and use the controller's timeout when waiting for a reply. */

    // Determine which control action to perform based on the set control type
    switch (test_params->control_type) {

        case 1:

            // Declare the GETREADY message buffer and its size
            char get_ready_message[512];
            size_t message_size = sizeof(get_ready_message);

            // Prepare the GETREADY message with the test parameters
            if (get_ready_formatter(test_params, get_ready_message, message_size) != 0) {
                fprintf(stderr, "[ERROR] - Failed to format the GETREADY message.\n");
                return -1;
            }

            // Send the GETREADY message and wait for the reply
            if (message_handler(test_controller, get_ready_message, "READY") != 0) {
                return -1;
            }

            return 0;

        case 2:
            
            // Send the STOP command and wait for the reply
            if (message_handler(test_controller, "STOP\n", "SAVED") != 0) {
                return -1;
            }

            return 0;

        case 3:

            // Send the END command directly and exit out
            if (controller_send(test_controller, "END\n") != 0) {
                fprintf(stderr, "[ERROR] - Failed to send the end command.\n");
                return -1;
            }

            return 0;

        case 4:

            // Send the ABORT command without waiting for a reply
            if (controller_send(test_controller, "ABORT\n") != 0) {
                fprintf(stderr, "[ERROR] - Failed to send the abort command.\n");
                return -1;
            }

            return 0;

        default:

            // Output an error message for an invalid control type and return failure
            fprintf(stderr, "[ERROR] - Invalid control type specified.\n");
            return -1;

    }

}
