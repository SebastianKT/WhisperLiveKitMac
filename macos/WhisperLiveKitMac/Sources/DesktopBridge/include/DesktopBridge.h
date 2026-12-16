#pragma once
#include <stdbool.h>
#include <stdint.h>

// One serialized session. Read returns PCM bytes, 0 for idle, -1 for EOF, -2 for overflow.
typedef int (*WLKRead)(void *, uint8_t *, int);
typedef void (*WLKEmit)(void *, const char *);
bool wlk_embedded(void);
bool wlk_run(const char *home, const char *options, void *context, WLKRead read, WLKEmit emit);
