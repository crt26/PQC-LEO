/*
Copyright (c) 2023-2026 Callum Turino
SPDX-License-Identifier: MIT

This script implements the PQC-LEO network controller backend for control
signalling over UDP. It initialises local and remote socket endpoints,
receives control messages from the configured socket, transmits outbound
commands to the remote endpoint, and performs clean shutdown of socket
resources when testing operations complete.
*/

#include <errno.h>
#include <poll.h>
#include <network_controller.h>

//-------------------------------------------------------------------------------------------------------------------------------
int network_controller_init(NetworkController *network_controller) {
    /*  Function for initialising the network controller with the specified UDP settings. It will create the UDP socket, 
        configure the local and remote addresses, and bind the socket to the local address and port. It will return any 
        errors encountered during this process. */

    // Ensure that the network controller struct is valid
    if (network_controller == NULL) {
        fprintf(stderr, "[ERROR] - The NetworkController instance is NULL\n");
        return -1;
    }

    // Create the UDP socket
    network_controller->udp_socket = socket(AF_INET, SOCK_DGRAM, 0);
    if (network_controller->udp_socket < 0) {
        fprintf(stderr, "[ERROR] - Unable to create UDP socket\n");
        return -1;
    }

    // Configure the local listening address
    memset(&network_controller->local_addr, 0, sizeof(network_controller->local_addr));
    network_controller->local_addr.sin_family = AF_INET;
    network_controller->local_addr.sin_port = htons(network_controller->local_port);
    inet_pton(AF_INET, network_controller->local_address, &network_controller->local_addr.sin_addr);

    // Bind the local address and port to the socket
    if (bind(network_controller->udp_socket, (struct sockaddr *)&network_controller->local_addr, sizeof(network_controller->local_addr)) != 0) {

        // Report the bind error and close the socket before returning
        fprintf(stderr, "[ERROR] - Failed to bind the UDP control socket: %s\n", strerror(errno));
        close(network_controller->udp_socket);
        network_controller->udp_socket = -1;
        return -1;

    }

    // Configure the remote address
    memset(&network_controller->remote_addr, 0, sizeof(network_controller->remote_addr));
    network_controller->remote_addr.sin_family = AF_INET;
    network_controller->remote_addr.sin_port = htons(network_controller->remote_port);
    inet_pton(AF_INET, network_controller->remote_address, &network_controller->remote_addr.sin_addr);

    return 0;

}

//-------------------------------------------------------------------------------------------------------------------------------
int network_controller_receiver(NetworkController *network_controller, char *message, size_t message_size, int timeout_ms) {
    /*  Function for receiving a message from the UDP socket and storing it in the provided buffer. A positive timeout limits
        how long the receive waits for a message. */

    // Ensure that the network controller struct is valid
    if (network_controller == NULL) {
        fprintf(stderr, "[ERROR] - The NetworkController instance is NULL\n");
        return -1;
    }

    // Use a blocking receive by default so recvfrom() can wait indefinitely
    int receive_flags = 0;

    // Wait up to timeout_ms for a datagram if a reply deadline was set
    if (timeout_ms > 0) {

        // Watch the UDP socket for incoming data
        struct pollfd network_socket = {
            .fd = network_controller->udp_socket,
            .events = POLLIN
        };

        // Return an error if poll() fails or the socket does not become readable in time
        if (poll(&network_socket, 1, timeout_ms) <= 0 || !(network_socket.revents & POLLIN)) {
            fprintf(stderr, "[ERROR] - Failed to receive a network control message within %d ms.\n", timeout_ms);
            return -1;
        }

        // Use a non-blocking receive in case the datagram is no longer available
        receive_flags = MSG_DONTWAIT;

    }

    // Receive the message from the UDP socket, returning the full datagram length so oversized messages can be detected
    ssize_t bytes_received = recvfrom(network_controller->udp_socket, message, message_size - 1, receive_flags | MSG_TRUNC, NULL, NULL);
    if (bytes_received < 0) {
        fprintf(stderr, "[ERROR] - Failed to receive message\n");
        return -1;
    }

    // Ensure that the whole message fitted in the buffer
    if ((size_t)bytes_received > message_size - 1) {
        fprintf(stderr, "[ERROR] - Received message is too long.\n");
        return -1;
    }

    // Remove any trailing newline characters from the received message
    while (bytes_received > 0 && (message[bytes_received - 1] == '\n' || message[bytes_received - 1] == '\r')) {
        message[--bytes_received] = '\0';
    }

    // Null terminate the received message
    message[bytes_received] = '\0';

    return 0;

}

//-------------------------------------------------------------------------------------------------------------------------------
int network_controller_send(NetworkController *network_controller, char *message) {
    /*  Function for sending messages through the UDP socket. It will send a message to the remote address and return any 
        errors encountered during this process. */

    // Ensure that the network controller struct is valid
    if (network_controller == NULL) {
        fprintf(stderr, "[ERROR] - The NetworkController instance is NULL\n");
        return -1;
    }

    // Ensure that the message is not empty
    if (message[0] == '\0') {
        fprintf(stderr, "[ERROR] - The command message is empty\n");
        return -1;
    }

    // Send the message to the remote address
    ssize_t bytes_sent = sendto(
        network_controller->udp_socket, message, strlen(message), 0,
        (struct sockaddr *)&network_controller->remote_addr, sizeof(network_controller->remote_addr)
    );

    // Check the send result before the caller waits for a reply
    if (bytes_sent < 0) {
        fprintf(stderr, "[ERROR] - Failed to send network control message: %s\n", strerror(errno));
        return -1;
    }

    return 0;

}

//-------------------------------------------------------------------------------------------------------------------------------
int network_controller_close(NetworkController *network_controller) {
    /*  Function for closing the UDP socket and cleaning up the network controller. It will close the socket if it is open and 
        reset the socket file descriptor. It will return any errors encountered during this process. */
    
    // Ensure that the network controller struct is correctly initialised
    if (!network_controller){
        return -1;
    }

    // Close the UDP socket if it is open
    if (network_controller->udp_socket >= 0) {
        close(network_controller->udp_socket);
        network_controller->udp_socket = -1;
    }
    
    return 0;
    
}
