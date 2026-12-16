#pragma once
#include <stdbool.h>
#include <stdint.h>

// One serialized session. Read returns PCM bytes, 0 for idle, -1 for EOF, -2 for overflow.
typedef int (*WLKRead)(void *, uint8_t *, int);
typedef void (*WLKEmit)(void *, const char *);
bool wlk_embedded(void);
bool wlk_run(const char *home, const char *options, void *context, WLKRead read, WLKEmit emit);

typedef struct WLKNdi WLKNdi;
WLKNdi *wlk_ndi_open(const char *library, const char *name);
void wlk_ndi_send(WLKNdi *sender, const uint8_t *pixels, int width, int height);
int wlk_ndi_receivers(WLKNdi *sender);
void wlk_ndi_close(WLKNdi *sender);
void wlk_straight_alpha(uint8_t *pixels, int count);
