/* Minimal main program -- everything is loaded from the library */

#include "Python.h"

#ifdef MS_WINDOWS
#ifdef ONEPY_AUTORUN
#include "onepy_autorun.h"
#endif
int
wmain(int argc, wchar_t **argv)
{
#ifdef ONEPY_AUTORUN
    return onepy_main(argc, argv);
#else
    return Py_Main(argc, argv);
#endif
}
#else
int
main(int argc, char **argv)
{
    return Py_BytesMain(argc, argv);
}
#endif
