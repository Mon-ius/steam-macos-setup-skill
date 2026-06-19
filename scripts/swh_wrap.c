/* swh_wrap.exe -- IFEO "Debugger" shim for steamwebhelper.exe under GPTK Wine.
 *
 * Why: GPTK's Wine 7.7 has no kernelbase cmdline-append patch, so we cannot inject
 * Chromium flags into steamwebhelper.exe the way the self-built Wine 11 build does.
 * Without --disable-software-rasterizer, Chromium 126's in-process GPU tries the
 * SwiftShader Vulkan ICD (vkCreateInstance), which JIT-faults under Rosetta and
 * crash-loops the browser -> no login UI. We install this exe as the
 * Image-File-Execution-Options "Debugger" for steamwebhelper.exe. Wine then launches:
 *     swh_wrap.exe "<...>\steamwebhelper.exe" <original args...>
 * and we re-exec the helper with the two missing flags appended. We launch a
 * differently-named hardlink (swh_real.exe) of the helper so IFEO does NOT match it
 * again (no infinite recursion); steamwebhelper.exe itself stays byte-identical so
 * Steam's integrity/CRC check still passes. We wait and propagate the exit code so
 * Steam sees a normal helper lifetime.
 */
#include <windows.h>

/* the renamed (hardlinked) real helper, same dir as steamwebhelper.exe */
static const wchar_t *REAL =
    L"\"C:\\Program Files (x86)\\Steam\\bin\\cef\\cef.win64\\swh_real.exe\"";
static const wchar_t *EXTRA =
    L" --disable-software-rasterizer --disable-gpu-watchdog";

/* advance past one command-line token (quote-aware) and any trailing whitespace */
static wchar_t *skip_token(wchar_t *p)
{
    if (*p == L'"') { p++; while (*p && *p != L'"') p++; if (*p == L'"') p++; }
    else            { while (*p && *p != L' ' && *p != L'\t') p++; }
    while (*p == L' ' || *p == L'\t') p++;
    return p;
}

int WINAPI wWinMain(HINSTANCE inst, HINSTANCE prev, LPWSTR cmdline, int show)
{
    (void)inst; (void)prev; (void)cmdline; (void)show;

    wchar_t *full = GetCommandLineW();
    wchar_t *rest = skip_token(full);   /* skip swh_wrap.exe   -> "steamwebhelper.exe" args... */
    wchar_t *args = skip_token(rest);   /* skip the helper exe -> args... only                 */

    size_t n = lstrlenW(REAL) + 1 + lstrlenW(args) + lstrlenW(EXTRA) + 1;
    wchar_t *line = (wchar_t *)HeapAlloc(GetProcessHeap(), 0, n * sizeof(wchar_t));
    if (!line) return (int)GetLastError();
    lstrcpyW(line, REAL);
    lstrcatW(line, L" ");
    lstrcatW(line, args);
    lstrcatW(line, EXTRA);

    STARTUPINFOW si; PROCESS_INFORMATION pi;
    ZeroMemory(&si, sizeof si); si.cb = sizeof si;
    ZeroMemory(&pi, sizeof pi);

    if (!CreateProcessW(NULL, line, NULL, NULL, TRUE, 0, NULL, NULL, &si, &pi))
        return (int)GetLastError();

    WaitForSingleObject(pi.hProcess, INFINITE);
    DWORD code = 0; GetExitCodeProcess(pi.hProcess, &code);
    CloseHandle(pi.hProcess); CloseHandle(pi.hThread);
    return (int)code;
}
