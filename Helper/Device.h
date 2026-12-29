#pragma once
#include <stddef.h>
#include <stdint.h>
enum { MD_OK, MD_ABSENT, MD_UNSUPPORTED, MD_FAILED };
enum { MD_READ, MD_DARK, MD_NORMAL };
enum { MD_LID, MD_POWER, MD_SLEEP, MD_WAKE };
typedef struct {
    int status;
    uint32_t selector, pwm0, pwm3;
    int wrote;
    char version[24];
    char reason[240];
} MDResponse;
int md_lid_closed(void);
int md_subscribe(void (*handler)(int, int));
MDResponse md_command(int mode);
const char *md_text(const MDResponse *answer, int version);
