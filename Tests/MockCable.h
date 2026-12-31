#pragma once
#include "Device.h"

void md_test_port_error(int status);
void md_test_lid(int closed);
void md_test_power(int present, int brightness);
void md_test_failed(int failures);
int md_test_writes(void);
int md_test_brightness(void);
int md_test_calls(void);
void md_test_sleep(int awake);
