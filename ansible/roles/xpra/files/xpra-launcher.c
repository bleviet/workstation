/* Starts xpra inside Xpra.app, so that macOS shows "Xpra" and not "Python".
 * RESOURCES is the app's Contents/Resources folder, a Python venv. */
#include <Python.h>
#include <stdlib.h>

int main(int argc, char **argv)
{
    PyConfig config;
    PyStatus status;

    /* two files for GTK that Homebrew only has in gobject-introspection */
    setenv("GI_TYPELIB_PATH", RESOURCES "/lib/girepository-1.0", 1);

    PyConfig_InitPythonConfig(&config);
    config.parse_argv = 0; /* all options are for xpra */
    status = PyConfig_SetBytesArgv(&config, argc, argv);
    if (!PyStatus_Exception(status))
        status = PyConfig_SetBytesString(&config, &config.executable, RESOURCES "/bin/python3");
    if (!PyStatus_Exception(status))
        status = PyConfig_SetBytesString(&config, &config.run_filename, RESOURCES "/bin/xpra");
    if (!PyStatus_Exception(status))
        status = Py_InitializeFromConfig(&config);
    PyConfig_Clear(&config);
    if (PyStatus_Exception(status))
        Py_ExitStatusException(status);
    return Py_RunMain();
}
