#pragma once
#include <stddef.h>
#include <stdint.h>
enum {
    MD_OK,
    MD_ABSENT,
    MD_UNSUPPORTED,
    MD_FAILED,
    MD_PORT_MISSING,
    MD_PORT_MULTIPLE,
    MD_PORT_LAYOUT,
    MD_PORT_STATE,
    MD_PORT_IO
};
enum { MD_REASON, MD_VERSION, MD_PORT };
enum { MD_READ, MD_DARK, MD_NORMAL };
enum { MD_LID, MD_POWER, MD_SLEEP, MD_WAKE };
typedef struct {
    int status;
    uint32_t selector, pwm0, pwm3;
    int wrote;
    char version[24];
    char port[40];
    char reason[240];
} MDResponse;
int md_lid_closed(void);
int md_subscribe(void (*handler)(int, int));
MDResponse md_command(int mode);
const char *md_text(const MDResponse *answer, int field);
