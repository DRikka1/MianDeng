#include "MockCable.h"
#include <assert.h>
#include <stdio.h>

static int port_error;
void md_test_port_error(int status) {
    port_error = status;
}
static int lid, present = 1, level = 100, failures, writes, calls;
static void (*notify)(int, int);
int md_lid_closed(void) {
    return lid;
}
int md_subscribe(void (*callback)(int, int)) {
    notify = callback;
    return 7;
}
void md_test_lid(int closed) {
    lid = closed;
    notify(MD_LID, lid);
}
void md_test_power(int connected, int brightness) {
    present = connected;
    level = brightness;
    notify(MD_POWER, lid);
}
void md_test_sleep(int awake) {
    notify(awake ? MD_WAKE : MD_SLEEP, lid);
}
int md_test_writes(void) {
    return writes;
}
int md_test_brightness(void) {
    return level;
}
int md_test_calls(void) {
    return calls;
}
void md_test_failed(int n) {
    failures = n;
}
const char *md_text(const MDResponse *value, int isVersion) {
    return isVersion == MD_PORT ? value->port : isVersion == MD_VERSION ? value->version : value->reason;
}
MDResponse md_command(int mode) {
    assert(mode >= MD_READ && mode <= MD_NORMAL);
    calls++;
    MDResponse r = {.status = MD_ABSENT};
    snprintf(r.port, sizeof(r.port), "AppleTCControllerType11");
    if (port_error) {
        r.status = port_error;
        return r;
    }
    if (!present) return r;
    snprintf(r.version, sizeof(r.version), "3.2.0");
    if (failures > 0) {
        failures--;
        r.status = MD_FAILED;
        return r;
    }
    if (mode != MD_READ) {
        writes++;
        level = mode == MD_DARK ? 0 : 100;
        r.wrote = 2;
    }
    r.status = MD_OK;
    r.selector = 2;
    r.pwm0 = level == 0 ? 0 : 6726;
    r.pwm3 = level == 0 ? 0 : 7495;
    return r;
}
