/* Optional extension modules compiled into pythoncore.
   Keep this list in sync with PCbuild/pythonbuiltins.props. */

#ifndef ONEPY_CONFIG_BUILTIN_MODULES_H
#define ONEPY_CONFIG_BUILTIN_MODULES_H

extern PyObject* PyInit__asyncio(void);
extern PyObject* PyInit__bz2(void);
extern PyObject* PyInit__ctypes(void);
extern PyObject* PyInit__decimal(void);
extern PyObject* PyInit__elementtree(void);
extern PyObject* PyInit__hashlib(void);
extern PyObject* PyInit__lzma(void);
extern PyObject* PyInit__multiprocessing(void);
extern PyObject* PyInit__overlapped(void);
extern PyObject* PyInit__queue(void);
extern PyObject* PyInit__remote_debugging(void);
extern PyObject* PyInit__socket(void);
extern PyObject* PyInit__sqlite3(void);
extern PyObject* PyInit__ssl(void);
extern PyObject* PyInit__uuid(void);
extern PyObject* PyInit__wmi(void);
extern PyObject* PyInit__zoneinfo(void);
extern PyObject* PyInit__zstd(void);
extern PyObject* PyInit_pyexpat(void);
extern PyObject* PyInit_select(void);
extern PyObject* PyInit_unicodedata(void);
extern PyObject* PyInit_winsound(void);

#define ONEPY_BUILTIN_MODULES \
    {"_asyncio", PyInit__asyncio}, \
    {"_bz2", PyInit__bz2}, \
    {"_ctypes", PyInit__ctypes}, \
    {"_decimal", PyInit__decimal}, \
    {"_elementtree", PyInit__elementtree}, \
    {"_hashlib", PyInit__hashlib}, \
    {"_lzma", PyInit__lzma}, \
    {"_multiprocessing", PyInit__multiprocessing}, \
    {"_overlapped", PyInit__overlapped}, \
    {"_queue", PyInit__queue}, \
    {"_remote_debugging", PyInit__remote_debugging}, \
    {"_socket", PyInit__socket}, \
    {"_sqlite3", PyInit__sqlite3}, \
    {"_ssl", PyInit__ssl}, \
    {"_uuid", PyInit__uuid}, \
    {"_wmi", PyInit__wmi}, \
    {"_zoneinfo", PyInit__zoneinfo}, \
    {"_zstd", PyInit__zstd}, \
    {"pyexpat", PyInit_pyexpat}, \
    {"select", PyInit_select}, \
    {"unicodedata", PyInit_unicodedata}, \
    {"winsound", PyInit_winsound},

#endif  /* ONEPY_CONFIG_BUILTIN_MODULES_H */
