#pragma once

#include <IOKit/IOKitLib.h>
#include <stdbool.h>

/* Only registry properties are read during discovery. Both returned handles
 * are owned by the caller, and are set only after a successful lookup. */
typedef enum { PORT_UNKNOWN, PORT_HPM, PORT_TC } MDPortLayout;
typedef enum {
    PORT_OK,
    PORT_UNPLUGGED,
    PORT_NOT_FOUND,
    PORT_MULTIPLE,
    PORT_LAYOUT,
    PORT_STATE_UNKNOWN,
    PORT_IO
} MDPortStatus;

typedef struct {
    MDPortLayout layout;
    MDPortStatus status;
} MDPortInfo;

MDPortStatus md_find_port(io_service_t *port, io_service_t *controller, MDPortInfo *info);
bool md_port_connected(io_service_t port);
const char *md_port_name(MDPortLayout layout);
