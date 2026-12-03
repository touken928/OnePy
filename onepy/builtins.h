/* Extension modules compiled into the OnePy executable.
   Keep this list in sync with onepy/onepy.targets. */

#ifndef ONEPY_BUILTINS_H
#define ONEPY_BUILTINS_H

#include "Python.h"

#define ONEPY_BUILTIN_MODULES(X) \
    X(_asyncio) \
    X(_bz2) \
    X(_ctypes) \
    X(_decimal) \
    X(_elementtree) \
    X(_hashlib) \
    X(_lzma) \
    X(_multiprocessing) \
    X(_overlapped) \
    X(_queue) \
    X(_remote_debugging) \
    X(_socket) \
    X(_sqlite3) \
    X(_ssl) \
    X(_uuid) \
    X(_wmi) \
    X(_zoneinfo) \
    X(_zstd) \
    X(pyexpat) \
    X(select) \
    X(unicodedata) \
    X(winsound)

#define ONEPY_DECLARE_INIT(name) extern PyObject *PyInit_##name(void);
ONEPY_BUILTIN_MODULES(ONEPY_DECLARE_INIT)
#undef ONEPY_DECLARE_INIT

#define ONEPY_INITTAB_ENTRY(name) {#name, PyInit_##name},
static struct _inittab onepy_inittab[] = {
    ONEPY_BUILTIN_MODULES(ONEPY_INITTAB_ENTRY)
    {NULL, NULL}
};
#undef ONEPY_INITTAB_ENTRY

#endif  /* ONEPY_BUILTINS_H */
