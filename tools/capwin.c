/* capwin.c — enumerate visible top-level wine windows and dump each window's
 * GDI surface bits to a .bmp. This reads the IN-MEMORY window surface (what the
 * app has painted), NOT the macOS screen — so it works even though screencapture
 * of the Aqua desktop is TCC-blocked, and it tells us whether Steam's CEF content
 * is actually being PAINTED into the surface (vs the winemac.drv Cocoa present
 * being the thing that's blank).
 *
 * Build:  x86_64-w64-mingw32-gcc -O2 -o capwin.exe capwin.c -lgdi32 -luser32
 * Run:    wine capwin.exe            (dumps to C:\windows\temp\win_NN.bmp)
 */
#include <windows.h>
#include <stdio.h>

static int g_idx = 0;

static void save_bmp(const char *path, HBITMAP dib, BITMAPINFO *bi, void *bits)
{
    BITMAPFILEHEADER fh;
    DWORD imgsize = bi->bmiHeader.biSizeImage;
    FILE *f = fopen(path, "wb");
    if (!f) { printf("    !! fopen failed %s\n", path); return; }
    ZeroMemory(&fh, sizeof fh);
    fh.bfType = 0x4D42; /* 'BM' */
    fh.bfOffBits = sizeof(BITMAPFILEHEADER) + sizeof(BITMAPINFOHEADER);
    fh.bfSize = fh.bfOffBits + imgsize;
    fwrite(&fh, sizeof fh, 1, f);
    fwrite(&bi->bmiHeader, sizeof(BITMAPINFOHEADER), 1, f);
    fwrite(bits, imgsize, 1, f);
    fclose(f);
    (void)dib;
}

/* returns fraction (0..1000) of pixels that are NOT near-white, to flag blankness */
static int nonwhite_permille(unsigned char *bits, int w, int h)
{
    long total = (long)w * h, nonwhite = 0, i;
    unsigned int *px = (unsigned int *)bits;
    for (i = 0; i < total; i++) {
        unsigned int p = px[i];
        int b = p & 0xff, g = (p >> 8) & 0xff, r = (p >> 16) & 0xff;
        if (r < 240 || g < 240 || b < 240) nonwhite++;
    }
    return total ? (int)(nonwhite * 1000 / total) : 0;
}

static BOOL CALLBACK enum_child_cb(HWND hwnd, LPARAM lp)
{
    RECT r; char cls[128] = ""; LONG st; DWORD pid = 0, tid;
    GetWindowRect(hwnd, &r);
    GetClassNameA(hwnd, cls, sizeof cls);
    st = GetWindowLongA(hwnd, GWL_STYLE);
    tid = GetWindowThreadProcessId(hwnd, &pid);
    printf("      child hwnd=%p %dx%d class='%s' vis=%d pid=%lu tid=%lu style=0x%08lx\n",
           hwnd, (int)(r.right-r.left), (int)(r.bottom-r.top), cls,
           (st & WS_VISIBLE) ? 1 : 0, (unsigned long)pid, (unsigned long)tid, (unsigned long)st);
    return TRUE;
}

static BOOL CALLBACK enum_cb(HWND hwnd, LPARAM lp)
{
    RECT r;
    char cls[128] = "", title[256] = "";
    int w, h, how;
    DWORD pid = 0, tid;
    if (!IsWindowVisible(hwnd)) return TRUE;
    GetWindowRect(hwnd, &r);
    w = r.right - r.left; h = r.bottom - r.top;
    if (w < 80 || h < 80) return TRUE;
    GetClassNameA(hwnd, cls, sizeof cls);
    GetWindowTextA(hwnd, title, sizeof title);
    tid = GetWindowThreadProcessId(hwnd, &pid);
    printf("[win %d] hwnd=%p %dx%d @(%d,%d) pid=%lu tid=%lu class='%s' title='%s'\n",
           g_idx, hwnd, w, h, (int)r.left, (int)r.top,
           (unsigned long)pid, (unsigned long)tid, cls, title);
    printf("    child windows:\n");
    EnumChildWindows(hwnd, enum_child_cb, 0);

    /* Try two capture methods into separate files:
     *   a) PrintWindow(PW_RENDERFULLCONTENT) — asks the window to render itself.
     *   b) BitBlt from GetWindowDC — copies the existing surface bits as-is.    */
    for (how = 0; how < 2; how++) {
        BITMAPINFO bi; void *bits = NULL; HDC memdc, wdc; HBITMAP dib, old;
        char path[256];
        ZeroMemory(&bi, sizeof bi);
        bi.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
        bi.bmiHeader.biWidth = w;
        bi.bmiHeader.biHeight = h;            /* bottom-up for .bmp */
        bi.bmiHeader.biPlanes = 1;
        bi.bmiHeader.biBitCount = 32;
        bi.bmiHeader.biCompression = BI_RGB;
        bi.bmiHeader.biSizeImage = w * h * 4;
        wdc = GetWindowDC(hwnd);
        memdc = CreateCompatibleDC(wdc);
        dib = CreateDIBSection(wdc, &bi, DIB_RGB_COLORS, &bits, NULL, 0);
        if (!dib || !bits) { printf("    !! CreateDIBSection failed\n"); if(wdc)ReleaseDC(hwnd,wdc); if(memdc)DeleteDC(memdc); continue; }
        old = SelectObject(memdc, dib);
        if (how == 0) {
            BOOL ok = PrintWindow(hwnd, memdc, PW_RENDERFULLCONTENT);
            printf("    PrintWindow(fullcontent)=%d", ok);
        } else {
            BOOL ok = BitBlt(memdc, 0, 0, w, h, wdc, 0, 0, SRCCOPY);
            printf("    BitBlt(windowDC)=%d", ok);
        }
        SelectObject(memdc, old);
        printf("  nonwhite=%d/1000\n", nonwhite_permille(bits, w, h));
        sprintf(path, "C:\\windows\\temp\\win_%02d_%s.bmp", g_idx, how==0?"print":"blit");
        save_bmp(path, dib, &bi, bits);
        DeleteObject(dib);
        DeleteDC(memdc);
        ReleaseDC(hwnd, wdc);
    }
    g_idx++;
    return TRUE;
}

/* Grab the entire desktop root surface via GetDC(NULL). In a wine virtual desktop this
 * reads the single shared backing surface that winemac flushes to the Cocoa window — i.e.
 * exactly what is (or isn't) on screen — and works cross-process (unlike per-window BitBlt). */
static void grab_screen(const char *tag)
{
    int w = GetSystemMetrics(SM_CXSCREEN), h = GetSystemMetrics(SM_CYSCREEN);
    HDC screen = GetDC(NULL), memdc = CreateCompatibleDC(screen);
    BITMAPINFO bi; void *bits = NULL; HBITMAP dib, old; char path[256]; BOOL ok;
    ZeroMemory(&bi, sizeof bi);
    bi.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
    bi.bmiHeader.biWidth = w; bi.bmiHeader.biHeight = h; bi.bmiHeader.biPlanes = 1;
    bi.bmiHeader.biBitCount = 32; bi.bmiHeader.biCompression = BI_RGB;
    bi.bmiHeader.biSizeImage = w * h * 4;
    dib = CreateDIBSection(screen, &bi, DIB_RGB_COLORS, &bits, NULL, 0);
    old = SelectObject(memdc, dib);
    ok = BitBlt(memdc, 0, 0, w, h, screen, 0, 0, SRCCOPY);
    printf("=== grab_screen %dx%d BitBlt=%d nonwhite=%d/1000 ===\n",
           w, h, ok, nonwhite_permille(bits, w, h));
    sprintf(path, "C:\\windows\\temp\\screen_%s.bmp", tag);
    save_bmp(path, dib, &bi, bits);
    SelectObject(memdc, old);
    DeleteObject(dib); DeleteDC(memdc); ReleaseDC(NULL, screen);
}

int main(int argc, char **argv)
{
    const char *desk = (argc > 1) ? argv[1] : NULL;
    if (desk) {
        HDESK h = OpenDesktopA(desk, 0, FALSE, DESKTOP_READOBJECTS | DESKTOP_ENUMERATE);
        printf("=== capwin: OpenDesktop('%s')=%p ===\n", desk, h);
        if (h) {
            if (!SetThreadDesktop(h)) printf("    !! SetThreadDesktop failed %lu\n", (unsigned long)GetLastError());
            grab_screen("vdesktop");
            printf("=== enumerating desktop '%s' windows ===\n", desk);
            EnumDesktopWindows(h, enum_cb, 0);
            printf("=== done, %d window(s) captured ===\n", g_idx);
            return 0;
        }
        printf("    (falling back to default desktop)\n");
    }
    printf("=== capwin: enumerating visible top-level windows ===\n");
    EnumWindows(enum_cb, 0);
    printf("=== done, %d window(s) captured to C:\\windows\\temp\\win_*.bmp ===\n", g_idx);
    return 0;
}
