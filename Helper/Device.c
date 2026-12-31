#include "Device.h"
#include "firmware.h"
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <IOKit/IOMessage.h>
#include <IOKit/ps/IOPowerSources.h>
#include <IOKit/pwr_mgt/IOPM.h>
#include <IOKit/pwr_mgt/IOPMLib.h>
#include <dispatch/dispatch.h>
#include <stdio.h>

const char *md_text(const MDResponse *answer, int field) {
    if (field == MD_PORT) return answer->port;
    return field == MD_VERSION ? answer->version : answer->reason;
}

// The only two non-query actions set both volatile brightness scales. Never
// change SMC colours, charging policy, calibration, or any power setting.
MDResponse md_command(int mode) {
    MDResponse r = {.status = MD_FAILED};
    if (mode != MD_DARK && mode != MD_NORMAL && mode != MD_READ) return r;
    FwClient c = {0};
    FwLedState led = {0};
    MDPortInfo probe = {0};
    int failed = fw_open(&c, &probe, r.reason, sizeof r.reason);
    snprintf(r.port, sizeof r.port, "%s", md_port_name(probe.layout));
    if (failed) {
        switch (probe.status) {
        case PORT_UNPLUGGED:
            r.status = MD_ABSENT;
            break;
        case PORT_NOT_FOUND:
            r.status = MD_PORT_MISSING;
            break;
        case PORT_MULTIPLE:
            r.status = MD_PORT_MULTIPLE;
            break;
        case PORT_LAYOUT:
            r.status = MD_PORT_LAYOUT;
            break;
        case PORT_STATE_UNKNOWN:
            r.status = MD_PORT_STATE;
            break;
        case PORT_IO:
            r.status = MD_PORT_IO;
            break;
        case PORT_OK:
            break; // The port exists but the plug-in or firmware read failed.
        }
        return r;
    }
    fw_format_version(c.version_word, r.version, sizeof r.version);
    if (c.version_length != 4 || c.version_word != FW_SUPPORTED_VERSION) {
        r.status = MD_UNSUPPORTED;
        goto done;
    }
    if (fw_read_led(&c, &led, r.reason, sizeof r.reason)) goto done;
    r.selector = led.color;
    r.pwm0 = led.pwm0;
    r.pwm3 = led.pwm3;
    if (mode != MD_READ) {
        unsigned brightness = mode == MD_DARK ? 0u : 100u;
        FwColor a = led.color == 1 ? FW_GREEN : FW_AMBER;
        FwColor b = a == FW_GREEN ? FW_AMBER : FW_GREEN;
        if (fw_set_brightness(&c, a, brightness, r.reason, sizeof r.reason)) goto done;
        r.wrote = 1;
        if (fw_set_brightness(&c, b, brightness, r.reason, sizeof r.reason)) goto done;
        r.wrote = 2;
    }
    r.status = MD_OK;
done:
    fw_close(&c);
    return r;
}

#ifndef MD_MOCK
static io_service_t domain;
static IONotificationPortRef lid_port, power_port;
static io_object_t lid_notice, power_notice;
static io_connect_t system_conn;
static CFRunLoopSourceRef source;
static void (*changed)(int, int);
static int get_closed(io_service_t entry) {
    if (!entry) return -1;
    CFTypeRef v =
        IORegistryEntryCreateCFProperty(entry, CFSTR("AppleClamshellState"), kCFAllocatorDefault, 0);
    int value = v && CFGetTypeID(v) == CFBooleanGetTypeID() ? CFBooleanGetValue(v) : -1;
    if (v) CFRelease(v);
    return value;
}
int md_lid_closed(void) {
    if (domain) return get_closed(domain);
    io_service_t entry = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"));
    int result = get_closed(entry);
    if (entry) IOObjectRelease(entry);
    return result;
}
static void clamshell(void *ctx, io_service_t obj, natural_t message, void *arg) {
    (void)ctx;
    (void)obj;
    if (message == kIOPMMessageClamshellStateChange)
        changed(MD_LID, ((uintptr_t)arg & kClamshellStateBit) != 0);
}
static void power(void *ctx) {
    (void)ctx;
    changed(MD_POWER, md_lid_closed());
}
static void on_system_notification(void *value) {
    changed((int)(intptr_t)value, md_lid_closed());
}
static void system_event(void *ctx, io_service_t obj, natural_t type, void *arg) {
    (void)ctx;
    (void)obj;
    // Acknowledge first. Never delay a sleep transition to wait for USB.
    if (type == kIOMessageCanSystemSleep || type == kIOMessageSystemWillSleep)
        IOAllowPowerChange(system_conn, (long)arg);
    if (type == kIOMessageSystemWillSleep)
        dispatch_async_f(dispatch_get_main_queue(), (void *)(intptr_t)MD_SLEEP, on_system_notification);
    if (type == kIOMessageSystemHasPoweredOn || type == kIOMessageSystemWillNotSleep)
        dispatch_async_f(dispatch_get_main_queue(), (void *)(intptr_t)MD_WAKE, on_system_notification);
}
int md_subscribe(void (*handler)(int, int)) {
    changed = handler;
    domain = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"));
    lid_port = IONotificationPortCreate(kIOMainPortDefault);
    int result = 0;
    if (domain && lid_port &&
        IOServiceAddInterestNotification(lid_port, domain, kIOGeneralInterest, clamshell, NULL,
                                         &lid_notice) == KERN_SUCCESS) {
        CFRunLoopAddSource(CFRunLoopGetMain(), IONotificationPortGetRunLoopSource(lid_port),
                           kCFRunLoopCommonModes);
        result |= 1;
    }
    source = IOPSNotificationCreateRunLoopSource(power, NULL);
    if (source) {
        CFRunLoopAddSource(CFRunLoopGetMain(), source, kCFRunLoopCommonModes);
        result |= 2;
    }
    system_conn = IORegisterForSystemPower(NULL, &power_port, system_event, &power_notice);
    if (system_conn && power_port) {
        // Sleep acknowledgements stay independent of the HPM calls on main.
        IONotificationPortSetDispatchQueue(power_port,
                                           dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0));
        result |= 4;
    }
    return result;
}
#endif
