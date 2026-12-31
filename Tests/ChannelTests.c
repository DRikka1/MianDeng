#include "Device.h"
#include "firmware.h"
#include <assert.h>
#include <stdio.h>

static int available = 1, mismatch = 0, writes = 0, failSecond = 0;
static uint32_t color = 2;
static FwColor channels[2];
static unsigned levels[2];
const char *md_port_name(MDPortLayout layout) {
    (void)layout;
    return "AppleTCControllerType11";
}
int fw_open(FwClient *c, MDPortInfo *info, char *err, size_t capacity) {
    if (!available) {
        info->status = PORT_UNPLUGGED;
        return -1;
    }
    (void)err;
    (void)capacity;
    c->version_length = 4;
    c->version_word = mismatch ? 0x03010000 : FW_SUPPORTED_VERSION;
    return 0;
}
void fw_close(FwClient *c) {
    (void)c;
}
void fw_format_version(uint32_t word, char *s, size_t n) {
    snprintf(s, n, "%x", word);
}
int fw_read_led(FwClient *c, FwLedState *s, char *err, size_t cap) {
    (void)c;
    (void)err;
    (void)cap;
    *s = (FwLedState){7495, 6726, color};
    return 0;
}
int fw_set_brightness(FwClient *c, FwColor ch, unsigned p, char *err, size_t cap) {
    (void)c;
    (void)err;
    (void)cap;
    assert(writes < 2);
    channels[writes] = ch;
    levels[writes] = p;
    writes++;
    return writes == 2 && failSecond ? -1 : 0;
}
int main(void) {
    assert(md_command(-2).status == MD_FAILED && writes == 0);
    available = 0;
    assert(md_command(MD_DARK).status == MD_ABSENT && writes == 0);
    available = 1;
    mismatch = 1;
    assert(md_command(MD_DARK).status == MD_UNSUPPORTED && writes == 0);
    mismatch = 0;
    MDResponse reply = md_command(MD_READ);
    assert(reply.pwm0 == 6726 && reply.pwm3 == 7495 && writes == 0);
    assert(md_command(MD_DARK).wrote == 2 && channels[0] == FW_AMBER && channels[1] == FW_GREEN &&
           !levels[0] && !levels[1]);
    color = 1;
    writes = 0;
    assert(md_command(MD_NORMAL).wrote == 2 && channels[0] == FW_GREEN && channels[1] == FW_AMBER &&
           levels[0] == 100 && levels[1] == 100);
    writes = 0;
    failSecond = 1;
    reply = md_command(MD_DARK);
    assert(reply.wrote == 1 && reply.status == MD_FAILED);
    puts("PASS firmware gate, 2 channels, read-only, restore, partial write");
}
