/* OnePy: run a sibling script when started without arguments. */

#ifndef ONEPY_AUTORUN_H
#define ONEPY_AUTORUN_H

#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <string.h>
#include <wchar.h>

/* Long paths are limited to 32767 characters on Windows. */
#define ONEPY_PATH_MAX 32768

/* Detach from the console for .pyw, so it behaves like pythonw.exe even when
   the console is hosted by Windows Terminal. */
static void
onepy_detach_console(void)
{
    HWND console = GetConsoleWindow();
    if (console != NULL) {
        ShowWindow(console, SW_HIDE);
    }
    FreeConsole();
}

static BOOL CALLBACK
onepy_find_window(HWND hwnd, LPARAM param)
{
    DWORD pid = 0;
    GetWindowThreadProcessId(hwnd, &pid);
    if (pid == GetCurrentProcessId() && IsWindowVisible(hwnd)) {
        *(BOOL *)param = TRUE;
        return FALSE;
    }
    return TRUE;
}

static BOOL
onepy_has_window(void)
{
    BOOL found = FALSE;
    EnumWindows(onepy_find_window, (LPARAM)&found);
    return found;
}

/* .pyw apps often leave non-daemon threads running after their last window
   closes. Exit once no visible window remains, so the executable is released. */
static DWORD WINAPI
onepy_watchdog(LPVOID param)
{
    while (!onepy_has_window()) {
        Sleep(200);
    }

    int gone_ms = 0;
    for (;;) {
        if (onepy_has_window()) {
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
    CreateThread(NULL, 0, onepy_watchdog, NULL, 0, NULL);
}

/* Turn path into the first existing <exe-stem>.py, .pyw, .pyc or .pyz. */
static int
onepy_find_script(wchar_t *path)
{
    static const wchar_t *extensions[] = {L".py", L".pyw", L".pyc", L".pyz"};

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
            return 1;
        }
    }
    return 0;
}

static int
onepy_main(int argc, wchar_t **argv)
{
    wchar_t script[ONEPY_PATH_MAX];
    if (argc == 1 && onepy_find_script(script)) {
        const wchar_t *ext = wcsrchr(script, L'.');
        if (ext != NULL && _wcsicmp(ext, L".pyw") == 0) {
            onepy_detach_console();
            onepy_start_watchdog();
        }
        wchar_t *autorun_argv[] = {argv[0], script, NULL};
        return Py_Main(2, autorun_argv);
    }
    return Py_Main(argc, argv);
}

#endif  /* ONEPY_AUTORUN_H */
