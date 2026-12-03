/* OnePy entry point: register built-in extensions and autorun sibling scripts. */

#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdio.h>
#include <string.h>
#include <wchar.h>

#include "Python.h"
#include "builtins.h"

/* Long paths are limited to 32767 characters on Windows. */
#define ONEPY_PATH_MAX 32768

/* Populated by DllMain in pythonXY.dll; point it at this executable so
   sys.dllhandle and ctypes.pythonapi work with the statically linked core. */
extern HMODULE PyWin_DLLhModule;

/* Detach from the console for .pyw, matching pythonw.exe. Only hide the
   console window when this process is its sole owner (e.g. Explorer launch),
   so an existing interactive terminal is not hidden. */
static void
onepy_detach_console(void)
{
    DWORD pids[2];
    if (GetConsoleProcessList(pids, 2) == 1) {
        HWND console = GetConsoleWindow();
        if (console != NULL) {
            ShowWindow(console, SW_HIDE);
        }
    }
    FreeConsole();
}

typedef struct {
    DWORD pid;
    BOOL found;
} onepy_window_search;

static BOOL CALLBACK
onepy_find_window(HWND hwnd, LPARAM param)
{
    onepy_window_search *search = (onepy_window_search *)param;
    DWORD pid = 0;
    GetWindowThreadProcessId(hwnd, &pid);
    if (pid == search->pid && IsWindowVisible(hwnd)) {
        search->found = TRUE;
        return FALSE;
    }
    return TRUE;
}

static BOOL
onepy_has_window(DWORD pid)
{
    onepy_window_search search = {pid, FALSE};
    EnumWindows(onepy_find_window, (LPARAM)&search);
    return search.found;
}

/* .pyw apps often leave non-daemon threads running after their last window
   closes. Exit once no visible window remains, so the executable is released. */
static DWORD WINAPI
onepy_watchdog(LPVOID param)
{
    (void)param;
    DWORD pid = GetCurrentProcessId();

    while (!onepy_has_window(pid)) {
        Sleep(200);
    }

    int gone_ms = 0;
    for (;;) {
        if (onepy_has_window(pid)) {
            gone_ms = 0;
        }
        else {
            gone_ms += 200;
            if (gone_ms >= 3000) {
                ExitProcess(0);
            }
        }
        Sleep(200);
    }
}

static void
onepy_start_watchdog(void)
{
    HANDLE thread = CreateThread(NULL, 0, onepy_watchdog, NULL, 0, NULL);
    if (thread != NULL) {
        CloseHandle(thread);
    }
}

/* Resolve path to the first existing <exe-stem>.py, .pyw, .pyc, or .pyz.
   Sets *is_pyw when the matched script has the .pyw extension. */
static int
onepy_find_script(wchar_t *path, int *is_pyw)
{
    static const wchar_t *const extensions[] = {
        L".py", L".pyw", L".pyc", L".pyz"
    };

    DWORD length = GetModuleFileNameW(NULL, path, ONEPY_PATH_MAX);
    if (length == 0 || length >= ONEPY_PATH_MAX) {
        return 0;
    }

    wchar_t *name = wcsrchr(path, L'\\');
    if (name == NULL) {
        name = wcsrchr(path, L'/');
    }
    name = (name != NULL) ? name + 1 : path;

    wchar_t *dot = wcsrchr(name, L'.');
    size_t stem_len = (dot != NULL) ? (size_t)(dot - path) : (size_t)length;

    for (size_t i = 0; i < Py_ARRAY_LENGTH(extensions); i++) {
        size_t ext_len = wcslen(extensions[i]);
        if (stem_len + ext_len >= ONEPY_PATH_MAX) {
            continue;
        }
        memcpy(path + stem_len, extensions[i],
               (ext_len + 1) * sizeof(wchar_t));
        DWORD attrs = GetFileAttributesW(path);
        if (attrs != INVALID_FILE_ATTRIBUTES
            && !(attrs & FILE_ATTRIBUTE_DIRECTORY))
        {
            *is_pyw = (i == 1);
            return 1;
        }
    }
    return 0;
}

int
wmain(int argc, wchar_t **argv)
{
    PyWin_DLLhModule = GetModuleHandleW(NULL);

    if (PyImport_ExtendInittab(onepy_inittab) != 0) {
        fputws(L"onepy: failed to register built-in modules\n", stderr);
        return 1;
    }

    static wchar_t script[ONEPY_PATH_MAX];
    int is_pyw = 0;
    if (argc == 1 && onepy_find_script(script, &is_pyw)) {
        if (is_pyw) {
            onepy_detach_console();
            onepy_start_watchdog();
        }
        wchar_t *autorun_argv[] = {argv[0], script, NULL};
        return Py_Main(2, autorun_argv);
    }
    return Py_Main(argc, argv);
}
