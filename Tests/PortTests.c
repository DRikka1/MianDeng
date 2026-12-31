/* Test the actual discovery, HPM transport, firmware gate and LED code. Only
 * the registry and the plug-in are fake. These tests never open a device. */
#include <assert.h>
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOCFPlugIn.h>
#include <IOKit/IOKitLib.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "Device.h"
#include "firmware.h"

enum { HPM = 1, TC = 2, PORT = 3, PARENT, HOST, EXTRA };
static struct {
    int layouts, active, numeric, badType, badNumber, badName, broken, invalid;
    int alias, duplicate, noPlugin, failedLookup, failParent, disconnect, shortRead;
    int refs[8], sent[3], opens, requests, ledWrites, color;
    const char *parent, *host;
    uint32_t version, brightness[3], last;
} stub;

static void setup(int layout) {
    memset(&stub, 0, sizeof stub);
    stub.layouts = layout;
    stub.parent = layout == TC ? "AppleHPMDevice" : "AppleHPMDeviceHALType3";
    stub.host = layout == TC ? "AppleHPMARMI2C" : "AppleHPM";
    stub.active = 1;
    stub.numeric = layout == TC;
    stub.version = FW_SUPPORTED_VERSION;
    stub.color = 2;
    stub.brightness[1] = stub.brightness[2] = 100;
}

static io_object_t retain_node(io_object_t node) {
    assert(node > 0 && node < 8);
    ++stub.refs[node];
    return node;
}
static void drop_node(io_object_t node) {
    assert(node > 0 && node < 8 && stub.refs[node] > 0);
    --stub.refs[node];
}

static CFMutableDictionaryRef matching_class(const char *class_name) {
    assert(!strcmp(class_name, "AppleHPMInterfaceType11") || !strcmp(class_name, "AppleTCControllerType11"));
    return (CFMutableDictionaryRef)(uintptr_t)(!strcmp(class_name, "AppleTCControllerType11") ? TC : HPM);
}
static IOReturn services(CFMutableDictionaryRef matching, io_iterator_t *out) {
    int layout = (int)(uintptr_t)matching;
    stub.sent[layout] = 0;
    if (stub.failedLookup == layout) return kIOReturnError;
    // Real IOKit can return success and IO_OBJECT_NULL for the other class.
    *out = (stub.layouts & layout) ? retain_node(layout) : IO_OBJECT_NULL;
    return kIOReturnSuccess;
}
static io_object_t next_node(io_iterator_t i) {
    assert(i == HPM || i == TC);
    if (!stub.sent[i]++) {
        if (i == TC && (stub.layouts & HPM) && !stub.alias) return retain_node(EXTRA);
        return retain_node(PORT);
    }
    return stub.duplicate && stub.sent[i] == 2 ? retain_node(EXTRA) : IO_OBJECT_NULL;
}
static CFTypeRef get_property(io_registry_entry_t node, CFStringRef key) {
    assert(node == PORT);
    int n;
    if (CFEqual(key, CFSTR("ConnectionActive"))) {
        if (stub.active < 0) return NULL;
        if (!stub.numeric) return CFRetain(stub.active ? kCFBooleanTrue : kCFBooleanFalse);
        n = stub.active;
    } else if (CFEqual(key, CFSTR("PortTypeDescription"))) {
        return CFRetain(stub.badName ? CFSTR("USB-C") : CFSTR("MagSafe 3"));
    } else if (CFEqual(key, CFSTR("PortType"))) {
        n = stub.badType ? 2 : 17;
    } else {
        assert(CFEqual(key, CFSTR("PortNumber")));
        n = stub.badNumber ? 2 : 1;
    }
    return CFNumberCreate(NULL, kCFNumberIntType, &n);
}
static IOReturn parent_of(io_registry_entry_t child, const char *plane, io_registry_entry_t *parent) {
    assert(!strcmp(plane, kIOServicePlane) && (child == PORT || child == PARENT));
    if (child == (io_object_t)stub.failParent) return kIOReturnNoDevice;
    *parent = retain_node(child == PORT ? PARENT : HOST);
    return kIOReturnSuccess;
}
static int conforms(io_object_t node, const char *name) {
    assert(node == PARENT || node == HOST);
    return !strcmp(node == PARENT ? stub.parent : stub.host, name);
}
static IOReturn plugin_for(io_service_t, IOCFPlugInInterface ***);
static void close_plugin(IOCFPlugInInterface **);
#define IOServiceMatching matching_class
#define IOServiceGetMatchingServices(p, m, i) services(m, i)
#define IOIteratorNext next_node
#define IOIteratorIsValid(i) (!stub.invalid)
#define IOObjectIsEqualTo(a, b) ((a) == (b))
#define IOObjectRelease drop_node
#define IORegistryEntryCreateCFProperty(e, k, a, b) get_property(e, k)
#define IORegistryEntryGetParentEntry parent_of
#define IOObjectConformsTo conforms
#define IOCreatePlugInInterfaceForService(s, type, id, p, score)                                             \
    ((void)(type), (void)(id), (void)(score), plugin_for(s, p))
#define IODestroyPlugInInterface close_plugin
#define MD_MOCK 1
#include "MagSafePort.c"
#include "hpm.c"
#include "firmware.c"
#include "Device.c"

typedef unsigned long long Word;
static IOReturn exchange(void *self, unsigned char route, Word cmd, Word input, Word ext, Word output,
                         Word response, unsigned short in_len, unsigned short out_len, Word timeout,
                         Word zero, unsigned flags) {
    assert(self && route == 1 && *(uint32_t *)cmd == ATOMIC_COMMAND);
    assert(timeout && !zero && !flags);
    uint32_t request = *(uint32_t *)ext;
    unsigned offset = request & 0xffff;
    uint32_t *out = (uint32_t *)output, *in = (uint32_t *)input;
    uint32_t bytes = out_len;
    if (++stub.requests == stub.disconnect) stub.active = 0;
    if (offset == 0x2800) {
        assert(!in_len && out_len == 24 && out);
        out[0] = stub.version;
        bytes = stub.shortRead ? 8 : 4;
    } else {
        assert(offset == 0x5000 && stub.version == FW_SUPPORTED_VERSION);
        if (in_len) {
            assert(!out_len && (in_len == 4 || in_len == 8));
            stub.last = in[0];
            if (in_len == 8) {
                unsigned ch = in[1] >> 16, level = in[1] & 0xffff;
                assert(stub.last == 0x10 && (ch == 1 || ch == 2) && (level == 0 || level == 100));
                stub.brightness[ch] = level;
                ++stub.ledWrites;
            } else
                assert(stub.last == 0x15);
        } else if (stub.last == 0x15) {
            assert(out_len == 12);
            out[2] = stub.color;
            out[0] = out[1] = stub.brightness[stub.color] ? 1000 : 0;
        } else {
            assert(out_len == 4 && stub.last == 0x10);
            out[0] = 0;
        }
    }
    *(uint32_t *)response = (1u << 30) | (bytes << 24) | (request & 0x1ffff);
    return kIOReturnSuccess;
}
static ULONG release_interface(void *obj) {
    assert(obj);
    return 0;
}
static HRESULT query(void *obj, REFIID iid, LPVOID *value) {
    (void)iid;
    assert(obj);
    static HpmInterface intf = {.Release = release_interface};
    static HpmInterface *ptr = &intf;
    intf.atomic = stub.broken ? NULL : exchange;
    *value = &ptr;
    return S_OK;
}
static IOReturn plugin_for(io_service_t node, IOCFPlugInInterface ***out) {
    assert(node == HOST && stub.refs[HOST] == 1 && stub.refs[PARENT] == 0);
    ++stub.opens;
    if (stub.noPlugin) return kIOReturnUnsupported;
    static IOCFPlugInInterface interface = {.QueryInterface = query};
    static IOCFPlugInInterface *ptr = &interface;
    *out = &ptr;
    return kIOReturnSuccess;
}
static void close_plugin(IOCFPlugInInterface **interface) {
    assert(interface);
}

static MDResponse run(int mode, int expected) {
    MDResponse result = md_command(mode);
    assert(result.status == expected);
    for (int n = 0; n < 8; ++n)
        assert(stub.refs[n] == 0);
    return result;
}
static void blocked(int status) {
    run(MD_DARK, status);
    assert(!stub.opens && !stub.requests && !stub.ledWrites);
}
int main(void) {
    for (int path = HPM; path <= TC; ++path) {
        for (int numeric = 0; numeric <= 1; ++numeric) {
            setup(path);
            stub.numeric = numeric;
            stub.color = numeric ? 1 : 2;
            MDResponse r = run(MD_READ, MD_OK);
            assert(!strcmp(r.port, path == TC ? "AppleTCControllerType11" : "AppleHPMInterfaceType11"));
            assert(!strcmp(r.version, "3.2.0") && r.pwm0 && !stub.ledWrites && stub.opens == 1);
            assert(run(MD_DARK, MD_OK).wrote == 2 && !stub.brightness[1] && !stub.brightness[2]);
            assert(!run(MD_READ, MD_OK).pwm3);
            assert(run(MD_NORMAL, MD_OK).wrote == 2 && stub.brightness[1] == 100 &&
                   stub.brightness[2] == 100);
            assert(run(MD_READ, MD_OK).pwm0 && stub.ledWrites == 4);
            setup(path);
            stub.numeric = numeric;
            stub.active = 0;
            blocked(MD_ABSENT);
        }
        setup(path);
        stub.active = -1;
        blocked(MD_PORT_STATE);
        setup(path);
        stub.numeric = 1;
        stub.active = 7;
        blocked(MD_PORT_STATE);
        setup(path);
        stub.badType = 1;
        blocked(MD_PORT_LAYOUT);
        setup(path);
        stub.badName = 1;
        blocked(MD_PORT_LAYOUT);
        setup(path);
        stub.badNumber = 1;
        blocked(MD_PORT_LAYOUT);
        setup(path);
        stub.parent = "Other";
        blocked(MD_PORT_LAYOUT);
        setup(path);
        stub.host = "Other";
        blocked(MD_PORT_LAYOUT);
        setup(path);
        stub.failParent = PORT;
        blocked(MD_PORT_LAYOUT);
        setup(path);
        stub.failParent = PARENT;
        blocked(MD_PORT_LAYOUT);
        setup(path);
        stub.failedLookup = TC;
        blocked(MD_PORT_IO);
        setup(path);
        stub.invalid = 1;
        blocked(MD_PORT_IO);
        setup(path);
        stub.duplicate = 1;
        blocked(MD_PORT_MULTIPLE);
        setup(path);
        stub.broken = 1;
        run(MD_DARK, MD_FAILED);
        assert(!stub.requests);
        setup(path);
        stub.noPlugin = 1;
        run(MD_DARK, MD_FAILED);
        assert(!stub.requests);
        setup(path);
        stub.version = 0x03010000;
        run(MD_DARK, MD_UNSUPPORTED);
        assert(stub.requests == 1);
        setup(path);
        stub.shortRead = 1;
        run(MD_DARK, MD_UNSUPPORTED);
        assert(stub.requests == 1);
        setup(path);
        stub.disconnect = 1;
        run(MD_DARK, MD_FAILED);
        assert(!stub.ledWrites);
        setup(path);
        stub.disconnect = 4;
        run(MD_DARK, MD_FAILED);
        assert(stub.ledWrites == 1);
    }
    setup(0);
    blocked(MD_PORT_MISSING);
    setup(HPM | TC);
    blocked(MD_PORT_MULTIPLE);
    setup(HPM | TC);
    stub.alias = 1;
    run(MD_READ, MD_OK);
    assert(stub.opens == 1);
    puts("PASS AppleTCControllerType11 and AppleHPMInterfaceType11: discovery, plug-in, 3.2.0, both LEDs, "
         "restore, errors, disconnects, duplicate rejection, reference balance");
    return 0;
}
