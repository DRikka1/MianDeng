#include "MagSafePort.h"
#include <CoreFoundation/CoreFoundation.h>

/* M1/M2 and newer Macs use distinct service trees. Never guess the device
 * from the charging source or enumerate ordinary USB-C ports for commands. */
static const char *const classes[] = {"", "AppleHPMInterfaceType11", "AppleTCControllerType11"};

const char *md_port_name(MDPortLayout layout) {
    return layout == PORT_TC || layout == PORT_HPM ? classes[layout] : "";
}

static CFTypeRef property(io_registry_entry_t node, CFStringRef key) {
    return IORegistryEntryCreateCFProperty(node, key, kCFAllocatorDefault, 0);
}

static int integer(CFTypeRef v) {
    int n;
    return v && CFGetTypeID(v) == CFNumberGetTypeID() && !CFNumberIsFloatType(v) &&
                   CFNumberGetValue(v, kCFNumberIntType, &n)
               ? n
               : -1;
}

static bool number_matches(io_service_t node, CFStringRef key, int expected) {
    CFTypeRef v = property(node, key);
    bool result = integer(v) == expected;
    if (v) CFRelease(v);
    return result;
}

static int connection_state(io_service_t port) {
    CFTypeRef v = property(port, CFSTR("ConnectionActive"));
    if (!v) return -1;
    int n = CFGetTypeID(v) == CFBooleanGetTypeID() ? (int)CFBooleanGetValue(v) : integer(v);
    CFRelease(v);
    return n == 0 || n == 1 ? n : -1;
}

bool md_port_connected(io_service_t port) {
    return connection_state(port) == 1;
}

static bool is_magsafe(io_service_t port) {
    CFTypeRef desc = property(port, CFSTR("PortTypeDescription"));
    bool match = desc && CFGetTypeID(desc) == CFStringGetTypeID() && CFEqual(desc, CFSTR("MagSafe 3"));
    if (desc) CFRelease(desc);
    return match && number_matches(port, CFSTR("PortType"), 17) &&
           number_matches(port, CFSTR("PortNumber"), 1);
}

static MDPortStatus collect(io_service_t *port, MDPortLayout *layout) {
    for (int i = PORT_HPM; i <= PORT_TC; ++i) {
        io_iterator_t iterator = IO_OBJECT_NULL;
        CFMutableDictionaryRef matching = IOServiceMatching(classes[i]);
        if (!matching) return PORT_IO;
        IOReturn result = IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator);
        if (result != kIOReturnSuccess) {
            if (iterator) IOObjectRelease(iterator);
            return PORT_IO;
        }
        // A class absent on this generation can produce success and a null
        // iterator. This is a normal empty result, including for the first class.
        if (!iterator) continue;
        io_service_t next;
        while ((next = IOIteratorNext(iterator))) {
            if (*port) {
                bool same = IOObjectIsEqualTo(*port, next);
                IOObjectRelease(next);
                if (!same) {
                    IOObjectRelease(iterator);
                    *layout = PORT_UNKNOWN;
                    return PORT_MULTIPLE;
                }
            } else {
                *port = next;
                *layout = (MDPortLayout)i;
            }
        }
        bool valid = IOIteratorIsValid(iterator);
        IOObjectRelease(iterator);
        if (!valid) return PORT_IO;
    }
    return *port ? PORT_OK : PORT_NOT_FOUND;
}

MDPortStatus md_find_port(io_service_t *out_port, io_service_t *out_controller, MDPortInfo *info) {
    *out_port = *out_controller = IO_OBJECT_NULL;
    *info = (MDPortInfo){0};
    io_service_t port = IO_OBJECT_NULL, parent = IO_OBJECT_NULL, controller = IO_OBJECT_NULL;
    info->status = collect(&port, &info->layout);
    if (info->status != PORT_OK) goto done;

    info->status = PORT_LAYOUT;
    if (!is_magsafe(port) ||
        IORegistryEntryGetParentEntry(port, kIOServicePlane, &parent) != kIOReturnSuccess || !parent)
        goto done;

    /* Match complete chains. In particular AppleHPMDevice itself is not the
     * plug-in host. It must belong to an AppleHPM controller on the same path. */
    if (info->layout == PORT_HPM) {
        if (!IOObjectConformsTo(parent, "AppleHPMDeviceHALType3")) goto done;
    } else if (!IOObjectConformsTo(parent, "AppleHPMDevice")) {
        goto done;
    }
    if (IORegistryEntryGetParentEntry(parent, kIOServicePlane, &controller) != kIOReturnSuccess ||
        !controller ||
        !(IOObjectConformsTo(controller, "AppleHPM") ||
          (info->layout == PORT_TC && IOObjectConformsTo(controller, "AppleHPMARMI2C"))))
        goto done;

    int active = connection_state(port);
    if (active != 1) {
        info->status = active == 0 ? PORT_UNPLUGGED : PORT_STATE_UNKNOWN;
        goto done;
    }

    info->status = PORT_OK;
    *out_port = port;
    *out_controller = controller;
done:
    if (parent) IOObjectRelease(parent);
    if (info->status != PORT_OK) {
        if (controller) IOObjectRelease(controller);
        if (port) IOObjectRelease(port);
    }
    return info->status;
}
