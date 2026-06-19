/* steam_shim_core.c -- hand-written minimal Steamworks shim (the IMPORTANT functions).
 *
 * Purpose: satisfy "Everything is Crab" (appid 3526710) Steamworks.NET DRM check so
 * SteamAPI_Init() succeeds and the game -- which the user OWNS and which already renders
 * fully under GPTK Wine -- proceeds to its menu instead of self-closing on the launcher gate.
 *
 * This file implements ONLY the ~30 functions whose return value matters for init + menu.
 * Every other referenced flat-API symbol (943 total) is emitted as a `return 0` stub by the
 * generator (steam_shim_gen.c) so no [DllImport] resolves to a missing export
 * (EntryPointNotFoundException). All flat methods ignore the interface `self` pointer; the
 * interface accessors just hand back one non-null dummy object.
 *
 * Account identity placeholders (replace with your own so the game shows your name /
 * ownership for a title you legally own):
 *   SteamID 76561197960265728  AppID 3526710  Persona "Player"
 */
#include <stdint.h>
#include <windows.h>

#define EXPORT __declspec(dllexport)
typedef uint32_t U32;
typedef uint64_t U64;

static const U64 STEAMID = 76561197960265728ULL;
static const U32 APPID   = 3526710u;

/* ---- tiny diagnostic logger (writes C:\steam_shim.log so we can see what the game calls) ---- */
static void shimlog(const char *msg) {
    HANDLE h = CreateFileA("C:\\steam_shim.log", FILE_APPEND_DATA, FILE_SHARE_READ | FILE_SHARE_WRITE,
                           NULL, OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, NULL);
    if (h == INVALID_HANDLE_VALUE) return;
    SetFilePointer(h, 0, NULL, FILE_END);
    DWORD wr; char buf[256]; int n = 0;
    while (msg[n] && n < 250) { buf[n] = msg[n]; n++; }
    buf[n++] = '\r'; buf[n++] = '\n';
    WriteFile(h, buf, n, &wr, NULL);
    CloseHandle(h);
}

/* One non-null dummy interface object handed back by every accessor. Flat methods never
 * dereference it -- it exists only so Steamworks.NET's "interface != IntPtr.Zero" checks pass. */
static char g_iface[256];
#define IFACE ((void *)g_iface)

/* ---------------- bootstrap / lifecycle ---------------- */
/* ESteamAPIInitResult: 0 = k_ESteamAPIInitResult_OK */
EXPORT int  SteamInternal_SteamAPI_Init(const char *versions, void *outErrMsg) { shimlog("SteamInternal_SteamAPI_Init -> OK(0)"); if (versions) shimlog(versions); (void)outErrMsg; return 0; }
EXPORT int  SteamAPI_InitFlat(void *outErrMsg) { (void)outErrMsg; return 0; }
EXPORT int  SteamAPI_Init(void) { shimlog("SteamAPI_Init(legacy) -> true"); return 1; } /* legacy bool API -> true */
EXPORT int  SteamAPI_InitSafe(void) { return 1; }
EXPORT int  SteamAPI_RestartAppIfNecessary(U32 appid) { (void)appid; return 0; } /* never restart */
EXPORT void SteamAPI_Shutdown(void) {}
EXPORT void SteamAPI_ReleaseCurrentThreadMemory(void) {}
EXPORT int  SteamAPI_IsSteamRunning(void) { return 1; }
EXPORT void SteamAPI_RunCallbacks(void) {}
EXPORT int  SteamAPI_GetHSteamUser(void) { return 1; }
EXPORT int  SteamAPI_GetHSteamPipe(void) { return 1; }
EXPORT void SteamAPI_SetMiniDumpComment(const char *c) { (void)c; }
EXPORT void SteamAPI_WriteMiniDump(U32 a, void *b, U32 c) { (void)a; (void)b; (void)c; }

/* callback registration: no-ops (we never deliver async callbacks) */
EXPORT void SteamAPI_RegisterCallback(void *p, int cb) { (void)p; (void)cb; }
EXPORT void SteamAPI_UnregisterCallback(void *p) { (void)p; }
EXPORT void SteamAPI_RegisterCallResult(void *p, U64 h) { (void)p; (void)h; }
EXPORT void SteamAPI_UnregisterCallResult(void *p, U64 h) { (void)p; (void)h; }

/* ---------------- interface accessors (must be non-null) ---------------- */
EXPORT void *SteamInternal_CreateInterface(const char *ver) { (void)ver; return IFACE; }
EXPORT void *SteamInternal_FindOrCreateUserInterface(int hUser, const char *ver) { (void)hUser; (void)ver; return IFACE; }
EXPORT void *SteamInternal_FindOrCreateGameServerInterface(int hUser, const char *ver) { (void)hUser; (void)ver; return IFACE; }
EXPORT void *SteamInternal_ContextInit(void *ctx) { (void)ctx; return IFACE; }

/* ---------------- manual callback dispatch (Steamworks.NET 20.x RunCallbacks path) ------- */
EXPORT void SteamAPI_ManualDispatch_Init(void) {}
EXPORT void SteamAPI_ManualDispatch_RunFrame(int pipe) { (void)pipe; }
EXPORT int  SteamAPI_ManualDispatch_GetNextCallback(int pipe, void *msg) { (void)pipe; (void)msg; return 0; } /* none queued */
EXPORT void SteamAPI_ManualDispatch_FreeLastCallback(int pipe) { (void)pipe; }
EXPORT int  SteamAPI_ManualDispatch_GetAPICallResult(int pipe, U64 call, void *cb, int cbsz, int iexp, unsigned char *pbFailed) {
    (void)pipe; (void)call; (void)cb; (void)cbsz; (void)iexp; if (pbFailed) *pbFailed = 0; return 0;
}

/* ---------------- ISteamUser ---------------- */
EXPORT int SteamAPI_ISteamUser_BLoggedOn(void *self) { (void)self; return 1; }
EXPORT U64 SteamAPI_ISteamUser_GetSteamID(void *self) { (void)self; return STEAMID; }
EXPORT int SteamAPI_ISteamUser_GetHSteamUser(void *self) { (void)self; return 1; }
EXPORT int SteamAPI_ISteamUser_BIsBehindNAT(void *self) { (void)self; return 0; }

/* ---------------- ISteamUtils ---------------- */
EXPORT U32 SteamAPI_ISteamUtils_GetAppID(void *self) { (void)self; return APPID; }
EXPORT int SteamAPI_ISteamUtils_IsSteamRunningOnSteamDeck(void *self) { (void)self; return 0; }
EXPORT int SteamAPI_ISteamUtils_IsSteamRunningInVR(void *self) { (void)self; return 0; }
EXPORT int SteamAPI_ISteamUtils_IsOverlayEnabled(void *self) { (void)self; return 0; }
EXPORT U32 SteamAPI_ISteamUtils_GetSecondsSinceAppActive(void *self) { (void)self; return 0; }

/* ---------------- ISteamApps (ownership / language) ---------------- */
EXPORT int SteamAPI_ISteamApps_BIsSubscribed(void *self) { (void)self; return 1; }
EXPORT int SteamAPI_ISteamApps_BIsSubscribedApp(void *self, U32 app) { (void)self; (void)app; return 1; }
EXPORT int SteamAPI_ISteamApps_BIsAppInstalled(void *self, U32 app) { (void)self; (void)app; return 1; }
EXPORT int SteamAPI_ISteamApps_BIsDlcInstalled(void *self, U32 app) { (void)self; (void)app; return 0; }
EXPORT int SteamAPI_ISteamApps_BIsVACBanned(void *self) { (void)self; return 0; }
EXPORT int SteamAPI_ISteamApps_BIsCybercafe(void *self) { (void)self; return 0; }
EXPORT int SteamAPI_ISteamApps_BIsLowViolence(void *self) { (void)self; return 0; }
EXPORT int SteamAPI_ISteamApps_BIsSubscribedFromFamilySharing(void *self) { (void)self; return 0; }
EXPORT int SteamAPI_ISteamApps_BIsSubscribedFromFreeWeekend(void *self) { (void)self; return 0; }
EXPORT const char *SteamAPI_ISteamApps_GetCurrentGameLanguage(void *self) { (void)self; return "english"; }
EXPORT const char *SteamAPI_ISteamApps_GetAvailableGameLanguages(void *self) { (void)self; return "english"; }
EXPORT U64 SteamAPI_ISteamApps_GetAppOwner(void *self) { (void)self; return STEAMID; }
EXPORT U32 SteamAPI_ISteamApps_GetAppBuildId(void *self) { (void)self; return 8213; }
EXPORT int SteamAPI_ISteamApps_GetCurrentBetaName(void *self, char *name, int cb) { (void)self; if (name && cb > 0) name[0] = 0; return 0; }

/* ---------------- ISteamFriends (display name) ---------------- */
EXPORT const char *SteamAPI_ISteamFriends_GetPersonaName(void *self) { (void)self; return "Player"; }
EXPORT int SteamAPI_ISteamFriends_GetPersonaState(void *self) { (void)self; return 1; } /* k_EPersonaStateOnline */

/* ---------------- ISteamUserStats (so stat/achievement init doesn't wedge) ------------- */
EXPORT int SteamAPI_ISteamUserStats_RequestCurrentStats(void *self) { (void)self; return 1; }
EXPORT int SteamAPI_ISteamUserStats_GetStatInt32(void *self, const char *n, int *p) { (void)self; (void)n; if (p) *p = 0; return 1; }
EXPORT int SteamAPI_ISteamUserStats_GetStatFloat(void *self, const char *n, float *p) { (void)self; (void)n; if (p) *p = 0.0f; return 1; }
EXPORT int SteamAPI_ISteamUserStats_GetAchievement(void *self, const char *n, unsigned char *p) { (void)self; (void)n; if (p) *p = 0; return 1; }
EXPORT int SteamAPI_ISteamUserStats_StoreStats(void *self) { (void)self; return 1; }

EXPORT int SteamAPI_ISteamUtils_GetAppID_log(void *self) { (void)self; return APPID; }

/* =========================================================================================
 *  WM_POINTER emulation for Unity 6's new Input System (the frozen-mouse fix).
 *
 *  Unity calls EnableMouseInPointer(TRUE) at input init and then drives Mouse.current from
 *  WM_POINTERUPDATE/DOWN/UP/WHEEL (reading the position from the message lParam, the type from
 *  GetPointerType). Under GPTK Wine 7.7 those messages never come, so the cursor freezes even
 *  though winemac.drv delivers WM_MOUSEMOVE normally (verified: notepad's mouse works).
 *
 *  build_pointer_fix.sh patches user32 so EnableMouseInPointer/IsMouseInPointerEnabled/
 *  GetPointerType SUCCEED. Here we supply the missing messages: subclass the game window and,
 *  for every classic WM_MOUSE*, synthesise the matching WM_POINTER* (screen coords in lParam,
 *  pointerId+flags in wParam) and feed it to Unity's original wndproc -- exactly what the
 *  community Wine patch does inside process_mouse_message, but done in-process so it works on
 *  the unmodifiable prebuilt GPTK Wine. The game already loads this DLL (Steamworks DRM), so
 *  no extra injection vector is needed.
 * ========================================================================================= */
#ifndef WM_POINTERUPDATE
#define WM_POINTERUPDATE 0x0245
#define WM_POINTERDOWN   0x0246
#define WM_POINTERUP     0x0247
#define WM_POINTERWHEEL  0x024E
#define WM_POINTERHWHEEL 0x024F
#endif
#define PMF_NEW        0x0001
#define PMF_INRANGE    0x0002
#define PMF_INCONTACT  0x0004
#define PMF_FIRSTBTN   0x0010
#define PMF_SECONDBTN  0x0020
#define PMF_THIRDBTN   0x0040
#define PMF_PRIMARY    0x2000

static WNDPROC g_orig[16];
static HWND    g_hooked[16];
static volatile LONG g_nhook = 0;

static WNDPROC orig_for(HWND h) {
    int n = g_nhook, i;
    for (i = 0; i < n; i++) if (g_hooked[i] == h) return g_orig[i];
    return NULL;
}

static LRESULT CALLBACK PointerSubProc(HWND hwnd, UINT msg, WPARAM w, LPARAM l) {
    WNDPROC orig = orig_for(hwnd);
    if (!orig) return DefWindowProcW(hwnd, msg, w, l);

    UINT pmsg = 0; WORD flags = PMF_PRIMARY;
    switch (msg) {
    case WM_MOUSEMOVE:
        pmsg = WM_POINTERUPDATE; flags |= PMF_INRANGE;
        if (w & MK_LBUTTON) flags |= PMF_INCONTACT | PMF_FIRSTBTN;
        if (w & MK_RBUTTON) flags |= PMF_INCONTACT | PMF_SECONDBTN;
        if (w & MK_MBUTTON) flags |= PMF_INCONTACT | PMF_THIRDBTN;
        break;
    case WM_LBUTTONDOWN: pmsg = WM_POINTERDOWN; flags |= PMF_INRANGE | PMF_INCONTACT | PMF_FIRSTBTN;  break;
    case WM_RBUTTONDOWN: pmsg = WM_POINTERDOWN; flags |= PMF_INRANGE | PMF_INCONTACT | PMF_SECONDBTN; break;
    case WM_MBUTTONDOWN: pmsg = WM_POINTERDOWN; flags |= PMF_INRANGE | PMF_INCONTACT | PMF_THIRDBTN;  break;
    case WM_LBUTTONUP: case WM_RBUTTONUP: case WM_MBUTTONUP:
        pmsg = WM_POINTERUP; flags |= PMF_INRANGE; break;
    case WM_MOUSEWHEEL:  pmsg = WM_POINTERWHEEL;  break;
    case WM_MOUSEHWHEEL: pmsg = WM_POINTERHWHEEL; break;
    default: break;
    }
    if (pmsg) {
        DWORD mp = (DWORD)GetMessagePos();              /* screen coords of this message */
        LPARAM lp = (LPARAM)MAKELONG((short)LOWORD(mp), (short)HIWORD(mp));
        WPARAM wp;
        if (pmsg == WM_POINTERWHEEL || pmsg == WM_POINTERHWHEEL)
            wp = (WPARAM)MAKELONG(1, GET_WHEEL_DELTA_WPARAM(w)); /* id=1, delta in hi word */
        else
            wp = (WPARAM)MAKELONG(1, flags);                     /* id=1, pointer flags    */
        CallWindowProcW(orig, hwnd, pmsg, wp, lp);
    }
    return CallWindowProcW(orig, hwnd, msg, w, l);
}

static BOOL CALLBACK enum_cb(HWND h, LPARAM p) {
    (void)p;
    DWORD pid = 0; GetWindowThreadProcessId(h, &pid);
    if (pid != GetCurrentProcessId()) return TRUE;
    if (!IsWindowVisible(h)) return TRUE;
    RECT r; GetClientRect(h, &r);
    if ((r.right - r.left) < 200 || (r.bottom - r.top) < 200) return TRUE;  /* skip tiny/helper windows */
    if (orig_for(h)) return TRUE;                                            /* already subclassed */
    if (g_nhook >= 16) return FALSE;
    WNDPROC orig = (WNDPROC)(LONG_PTR)SetWindowLongPtrW(h, GWLP_WNDPROC, (LONG_PTR)PointerSubProc);
    if (orig) {
        int i = g_nhook;
        g_hooked[i] = h; g_orig[i] = orig;
        InterlockedIncrement(&g_nhook);
        shimlog("WM_POINTER: subclassed game window");
    }
    return TRUE;
}

static DWORD WINAPI pointer_hook_thread(LPVOID a) {
    (void)a;
    for (;;) { EnumWindows(enum_cb, 0); Sleep(250); }   /* keep re-scanning: window may appear/recreate */
    return 0;
}

BOOL WINAPI DllMain(HINSTANCE h, DWORD reason, LPVOID r) {
    (void)r;
    if (reason == DLL_PROCESS_ATTACH) {
        DisableThreadLibraryCalls(h);
        shimlog("=== steam_api64 SHIM DllMain PROCESS_ATTACH ===");
        CreateThread(NULL, 0, pointer_hook_thread, NULL, 0, NULL);
    }
    return TRUE;
}
