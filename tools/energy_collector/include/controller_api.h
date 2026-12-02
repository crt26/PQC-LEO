/*
Copyright (c) 2023-2026 Callum Turino
SPDX-License-Identifier: MIT
*/

#ifndef CONTROL_SIGNALLER_H
#define CONTROL_SIGNALLER_H

#include "network_controller.h"
#include "serial_controller.h"

// Reply timeout setting for an indefinite wait
#define CONTROL_REPLY_TIMEOUT_DISABLED (-1)

/**
 * Stores controller configuration and backend instances for control signalling.
 *
 * @param control_type Selected communication method (`"serial"` or `"network"`).
 * @param serial_controller Serial controller instance and configuration.
 * @param network_controller Network controller instance and configuration.
 * @param control_reply_timeout_ms Time to wait for a collector control reply in milliseconds. After controller_init(), use 0 for the default or
  CONTROL_REPLY_TIMEOUT_DISABLED to wait indefinitely.
 */
typedef struct {
    char *control_type;
    SerialController serial_controller;
    NetworkController network_controller;
    int control_reply_timeout_ms;
} TestController;

/**
 * Initialises the active controller backend based on the control type set in passed `TestController` struct.
 *
 * @param controller Pointer to the test controller instance.
 * @return 0 on success, -1 if the controller is NULL, the control type is unsupported,
 * or the backend reports an initialisation failure.
 */ 
int controller_init(TestController *controller);

/**
 * Sends a control message using the selected communication method.
 *
 * @param controller Pointer to the test controller instance.
 * @param message Null-terminated message payload to send.
 * @return 0 on success, -1 if the control type is unsupported or the backend reports a send failure.
 */
int controller_send(TestController *controller, char *message);

/**
 * Receives a control message using the selected communication method.
 *
 * @param controller Pointer to the test controller instance.
 * @param message Buffer to store the received message.
 * @param message_size Size of the message buffer.
 * @param timeout_ms Maximum wait in milliseconds. A value of 0 allows an indefinite wait.
 * @return 0 on success or -1 on timeout or receive failure.
 */
int controller_receive(TestController *controller, char *message, size_t message_size, int timeout_ms);

/**
 * Closes the active controller backend based on the control type set in passed `TestController` struct.
 *
 * @param controller Pointer to the test controller instance.
 * @return 0 on success, -1 if the control type is unsupported or the backend reports a close failure.
 */
int controller_close(TestController *controller);

#endif
