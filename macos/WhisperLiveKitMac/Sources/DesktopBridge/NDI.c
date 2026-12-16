#include "DesktopBridge.h"
#include <dlfcn.h>
#include <stdlib.h>

// Public NDI Send API, v2 video frame ABI. Resolve the runtime only on opt-in.
typedef struct {
    const char *name, *groups;
    bool clock_video, clock_audio;
} SendSettings;

typedef struct {
    int width, height;
    uint32_t fourcc;
    int rate_n, rate_d;
    float aspect;
    int format;
    int64_t timecode;
    const uint8_t *pixels;
    int stride;
    const char *metadata;
    int64_t timestamp;
} VideoFrame;

struct WLKNdi {
    void *library, *handle;
    void (*destroy)(void);
    void (*release)(void *);
    void (*video)(void *, const VideoFrame *);
    int (*connections)(void *, uint32_t);
};

WLKNdi *wlk_ndi_open(const char *library, const char *name) {
    void *lib = dlopen(library, RTLD_LOCAL | RTLD_NOW);
    if (!lib) return NULL;
    WLKNdi *s = calloc(1, sizeof *s);
    if (!s) { dlclose(lib); return NULL; }
    s->library = lib;
    bool (*initialize)(void) = dlsym(lib, "NDIlib_initialize");
    void *(*create)(const SendSettings *) = dlsym(lib, "NDIlib_send_create");
    s->destroy = dlsym(lib, "NDIlib_destroy");
    s->release = dlsym(lib, "NDIlib_send_destroy");
    s->video = dlsym(lib, "NDIlib_send_send_video_v2");
    s->connections = dlsym(lib, "NDIlib_send_get_no_connections");
    if (!initialize || !create || !s->destroy || !s->release ||
        !s->video || !s->connections || !initialize()) {
        dlclose(lib);
        free(s);
        return NULL;
    }
    // A Swift dispatch timer clocks delivery, including repeated still frames.
    SendSettings settings = {.name = name};
    s->handle = create(&settings);
    if (!s->handle) { wlk_ndi_close(s); return NULL; }
    return s;
}

void wlk_ndi_send(WLKNdi *s, const uint8_t *pixels, int width, int height) {
    VideoFrame frame = {
        .width = width, .height = height, .fourcc = 0x41524742, // BGRA
        .rate_n = 30, .rate_d = 1, .aspect = (float)width / height,
        .format = 1, // progressive
        .timecode = INT64_MAX, .pixels = pixels, .stride = width * 4
    };
    s->video(s->handle, &frame); // synchronous, buffer can be reused on return
}

int wlk_ndi_receivers(WLKNdi *s) { return s->connections(s->handle, 0); }

void wlk_ndi_close(WLKNdi *s) {
    if (s->handle) s->release(s->handle);
    s->destroy();
    dlclose(s->library);
    free(s);
}

// Core Graphics premultiplies BGRA. NDI requires straight alpha.
void wlk_straight_alpha(uint8_t *p, int count) {
    for (int i = 0; i < count; i++, p += 4) {
        unsigned a = p[3];
        if (a == 0 || a == 255) continue;
        for (int c = 0; c < 3; c++) p[c] = (p[c] * 255u + a / 2) / a;
    }
}
