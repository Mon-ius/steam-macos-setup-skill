/* Proxy userenv.dll for steamwebhelper.exe under GPTK Wine.
 *
 * GPTK's Wine 7.7 has no way to inject Chromium flags into steamwebhelper.exe
 * (no kernelbase cmdline-append patch, no IFEO Debugger, no AppInit_DLLs in Wine).
 * Without --disable-software-rasterizer, Chromium 126's in-process GPU thread tries
 * the SwiftShader software GL/Vulkan path, which JIT-faults under Rosetta -> the
 * "Failed creating offscreen shared JS context" assert -> steamwebhelper crash-loops
 * -> no Steam login. The self-built Wine 11 injects that flag via a patched kernelbase;
 * we can't here, and porting kernelbase is global/risky to the (working) game.
 *
 * steamwebhelper.exe statically imports userenv.dll, so the loader maps this DLL before
 * Chromium's entry point runs. We shadow userenv.dll ONLY in cef.win64 (and only enable
 * native loading via the Steam launcher's WINEDLLOVERRIDES, so the game is untouched).
 * All real userenv exports are forwarded to userenv_orig.dll (a copy of the GPTK builtin)
 * via the accompanying .def, so every other process that loads us behaves normally.
 * Our DllMain runs the one-time hook: if we are the steamwebhelper BROWSER process, we
 * IAT-patch its GetCommandLineW import to return the original command line plus the two
 * missing flags. Chromium calls GetCommandLineW() in base::CommandLine::Init, so it sees
 * them. Renderer/GPU child processes carry "--type=" and are skipped.
 */
#include <windows.h>

static const wchar_t *EXTRA = L" --disable-software-rasterizer --disable-gpu-watchdog";
static wchar_t *g_newcmd = NULL;

static LPWSTR WINAPI MyGetCommandLineW(void) { return g_newcmd; }

/* case-insensitive "does s end with suffix" */
static int ends_with_i(const wchar_t *s, const wchar_t *suf)
{
    size_t ls = lstrlenW(s), lf = lstrlenW(suf);
    if (lf > ls) return 0;
    return CompareStringW(LOCALE_INVARIANT, NORM_IGNORECASE,
                          s + (ls - lf), (int)lf, suf, (int)lf) == CSTR_EQUAL;
}

static int contains(const wchar_t *hay, const wchar_t *needle)
{
    size_t ln = lstrlenW(needle);
    for (const wchar_t *p = hay; *p; p++) {
        if (CompareStringW(LOCALE_INVARIANT, 0, p, (int)ln, needle, (int)ln) == CSTR_EQUAL)
            return 1;
    }
    return 0;
}

/* overwrite every IAT slot in module `base` that imports a function named
 * GetCommandLineW (matched by name, so it works regardless of whether the import
 * is from KERNEL32, kernelbase, or an api-ms-win-core-processenvironment apiset). */
static void hook_module(BYTE *base)
{
    IMAGE_DOS_HEADER *dos = (IMAGE_DOS_HEADER *)base;
    if (dos->e_magic != IMAGE_DOS_SIGNATURE) return;
    IMAGE_NT_HEADERS *nt  = (IMAGE_NT_HEADERS *)(base + dos->e_lfanew);
    if (nt->Signature != IMAGE_NT_SIGNATURE) return;
    DWORD irva = nt->OptionalHeader.DataDirectory[IMAGE_DIRECTORY_ENTRY_IMPORT].VirtualAddress;
    if (!irva) return;
    IMAGE_IMPORT_DESCRIPTOR *imp = (IMAGE_IMPORT_DESCRIPTOR *)(base + irva);

    for (; imp->Name; imp++) {
        IMAGE_THUNK_DATA *oft = imp->OriginalFirstThunk
            ? (IMAGE_THUNK_DATA *)(base + imp->OriginalFirstThunk) : NULL;
        IMAGE_THUNK_DATA *ft  = (IMAGE_THUNK_DATA *)(base + imp->FirstThunk);
        IMAGE_THUNK_DATA *nm  = oft ? oft : ft;
        for (; nm->u1.AddressOfData; nm++, ft++) {
            if (nm->u1.Ordinal & IMAGE_ORDINAL_FLAG) continue;
            IMAGE_IMPORT_BY_NAME *ibn = (IMAGE_IMPORT_BY_NAME *)(base + nm->u1.AddressOfData);
            if (lstrcmpA((char *)ibn->Name, "GetCommandLineW") != 0) continue;
            if (ft->u1.Function == (ULONGLONG)(ULONG_PTR)&MyGetCommandLineW) continue;
            DWORD old;
            if (VirtualProtect(&ft->u1.Function, sizeof(ULONGLONG), PAGE_READWRITE, &old)) {
                ft->u1.Function = (ULONGLONG)(ULONG_PTR)&MyGetCommandLineW;
                VirtualProtect(&ft->u1.Function, sizeof(ULONGLONG), old, &old);
            }
        }
    }
}

/* Walk the PEB loader module list and hook every currently-loaded module.
 * steamwebhelper.exe statically imports both libcef.dll (where Chromium's
 * base::CommandLine::Init actually calls GetCommandLineW) and chrome_elf.dll, so
 * all are mapped + IAT-snapped before any DllMain runs -- patching only the main
 * exe (as before) would miss the real caller in libcef.dll. */
static void hook_all_modules(void)
{
    BYTE *peb = (BYTE *)__readgsqword(0x60);            /* x64: PEB at gs:[0x60] */
    BYTE *ldr = *(BYTE **)(peb + 0x18);                 /* PEB->Ldr             */
    if (!ldr) return;
    LIST_ENTRY *head = (LIST_ENTRY *)(ldr + 0x10);      /* InLoadOrderModuleList */
    for (LIST_ENTRY *cur = head->Flink; cur && cur != head; cur = cur->Flink) {
        BYTE *base = *(BYTE **)((BYTE *)cur + 0x30);    /* LDR_DATA_TABLE_ENTRY->DllBase */
        if (base) hook_module(base);
    }
}

BOOL WINAPI DllMain(HINSTANCE inst, DWORD reason, LPVOID reserved)
{
    if (reason != DLL_PROCESS_ATTACH) return TRUE;
    DisableThreadLibraryCalls(inst);

    wchar_t exe[MAX_PATH];
    if (!GetModuleFileNameW(NULL, exe, MAX_PATH)) return TRUE;
    if (!ends_with_i(exe, L"steamwebhelper.exe")) return TRUE;   /* only the helper */

    wchar_t *orig = GetCommandLineW();
    if (contains(orig, L"--type=")) return TRUE;                 /* browser only, not children */
    if (contains(orig, L"--disable-software-rasterizer")) return TRUE;

    size_t n = lstrlenW(orig) + lstrlenW(EXTRA) + 1;
    g_newcmd = (wchar_t *)HeapAlloc(GetProcessHeap(), 0, n * sizeof(wchar_t));
    if (!g_newcmd) return TRUE;
    lstrcpyW(g_newcmd, orig);
    lstrcatW(g_newcmd, EXTRA);

    hook_all_modules();

    /* optional proof-of-load marker: if WINE_SWH_PROXY_LOG names a file, append the
     * exe + rewritten command line there. Bring-up diagnostic only; no-op when unset. */
    wchar_t logpath[MAX_PATH];
    if (GetEnvironmentVariableW(L"WINE_SWH_PROXY_LOG", logpath, MAX_PATH)) {
        HANDLE h = CreateFileW(logpath, FILE_APPEND_DATA, FILE_SHARE_READ|FILE_SHARE_WRITE,
                               NULL, OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, NULL);
        if (h != INVALID_HANDLE_VALUE) {
            char buf[2048];
            int n = WideCharToMultiByte(CP_UTF8, 0, exe, -1, buf, sizeof buf - 2, NULL, NULL);
            if (n > 0) { buf[n-1] = '\n'; DWORD w; WriteFile(h, buf, n, &w, NULL); }
            n = WideCharToMultiByte(CP_UTF8, 0, g_newcmd, -1, buf, sizeof buf - 2, NULL, NULL);
            if (n > 0) { buf[n-1] = '\n'; DWORD w; WriteFile(h, buf, n, &w, NULL); }
            CloseHandle(h);
        }
    }
    return TRUE;
}
