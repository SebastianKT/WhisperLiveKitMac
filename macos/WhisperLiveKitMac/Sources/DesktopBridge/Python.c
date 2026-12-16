#include "DesktopBridge.h"

#ifdef WLK_EMBED
#include <Python.h>

typedef struct {
    void *context;
    WLKRead read;
    WLKEmit emit;
} Session;

static PyObject *poll_pcm(PyObject *capsule, PyObject *unused) {
    Session *session = PyCapsule_GetPointer(capsule, "WLK");
    uint8_t buffer[8192];
    int size = session->read(session->context, buffer, sizeof buffer);
    if (size == 0) Py_RETURN_NONE;
    if (size < -1) return PyErr_Format(PyExc_BufferError, "Audio input exceeded the 10 second buffer.");
    return PyBytes_FromStringAndSize((const char *)buffer, size == -1 ? 0 : size);
}

static PyObject *publish(PyObject *capsule, PyObject *value) {
    Session *session = PyCapsule_GetPointer(capsule, "WLK");
    const char *json = PyUnicode_AsUTF8(value);
    if (!json) return NULL;
    session->emit(session->context, json);
    Py_RETURN_NONE;
}

static bool initialize(const char *home) {
    PyConfig config;
    PyConfig_InitIsolatedConfig(&config);
    config.install_signal_handlers = 0;
    config.write_bytecode = 0;
    PyStatus status = PyConfig_SetBytesString(&config, &config.home, home);
    if (!PyStatus_Exception(status)) status = Py_InitializeFromConfig(&config);
    PyConfig_Clear(&config);
    if (PyStatus_Exception(status)) return false;
    PyEval_SaveThread();
    return true;
}

bool wlk_embedded(void) { return true; }

// The Swift worker serializes sessions. Keep the interpreter alive since MLX
// and PyTorch native extensions cannot be safely unloaded and reinitialized.
bool wlk_run(const char *home, const char *options, void *context, WLKRead read, WLKEmit emit) {
    static PyMethodDef poll_def = {"poll", poll_pcm, METH_NOARGS, NULL};
    static PyMethodDef emit_def = {"emit", publish, METH_O, NULL};
    if (!Py_IsInitialized() && !initialize(home)) return false;
    PyGILState_STATE gil = PyGILState_Ensure();
    Session session = {context, read, emit};
    PyObject *module = PyImport_ImportModule("wlk_desktop");
    PyObject *capsule = PyCapsule_New(&session, "WLK", NULL);
    PyObject *poll = capsule ? PyCFunction_New(&poll_def, capsule) : NULL;
    PyObject *send = capsule ? PyCFunction_New(&emit_def, capsule) : NULL;
    PyObject *result = module && poll && send
        ? PyObject_CallMethod(module, "run", "sOO", options, poll, send) : NULL;
    bool ok = result != NULL;
    if (!ok) PyErr_Print();
    Py_XDECREF(result);
    Py_XDECREF(send);
    Py_XDECREF(poll);
    Py_XDECREF(capsule);
    Py_XDECREF(module);
    PyGILState_Release(gil);
    return ok;
}
#else
// Plain swift run keeps the upstream WebSocket client available without Python.
bool wlk_embedded(void) { return false; }
bool wlk_run(const char *home, const char *options, void *context, WLKRead read, WLKEmit emit) {
    return false;
}
#endif
