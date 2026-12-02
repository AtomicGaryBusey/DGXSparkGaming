/* wgl-formatsweep32.c — can ANY pixel format be set, or none?
 *
 * WHY THIS EXISTS
 *   wgl-pixelformat32.c showed that a 32-bit PE under FEX fails SetPixelFormat
 *   on format 1 with GetLastError()==0, while the SAME SOURCE built 64-bit
 *   succeeds under FEX and the 32-bit build succeeds under Box64. That tested
 *   one format, which cannot distinguish:
 *
 *     "format 1 is unusable here"     -> a workaround exists: pick another
 *     "no format can ever be set"     -> the GLX drawable path is broken
 *
 *   id Tech 4 asks for format 1 specifically ("PIXELFORMAT 1 selected"), so if
 *   some other format works the games are one launch option away from running.
 *   That is worth one probe.
 *
 *   SetPixelFormat may only be called ONCE per window, so each format gets a
 *   fresh window. The windows are never shown -- this must stay runnable while
 *   someone is working on the machine.
 *
 * VERBOSE (-v), added 2026-12-01: on the RTX Spark both the 32- and 64-bit builds
 *   set 236 of 260 formats. The counts alone cannot say which 24 are refused or
 *   why. -v prints one line per REFUSED format with the descriptor fields that
 *   usually decide it (generic/GDI/palette/overlay), and how many formats share
 *   each flag pattern, so a driver policy shows up as one pattern.
 *
 * BUILD:
 *   i686-w64-mingw32-gcc-win32 -O1 -o fmt32.exe wgl-formatsweep32.c \
 *       -lopengl32 -lgdi32 -luser32
 */
#include <windows.h>
#include <stdio.h>
#include <string.h>

static void show(int f, const PIXELFORMATDESCRIPTOR *p, DWORD err) {
    printf("  REFUSED %3d err=%-5lu flags=0x%08lx type=%s color=%2u depth=%2u stencil=%u "
           "accum=%u aux=%u overlay/underlay=0x%02x%s%s%s%s%s%s\n",
           f, (unsigned long)err, (unsigned long)p->dwFlags,
           p->iPixelType == PFD_TYPE_RGBA ? "RGBA" : "INDEX",
           p->cColorBits, p->cDepthBits, p->cStencilBits, p->cAccumBits, p->cAuxBuffers,
           p->bReserved,
           (p->dwFlags & PFD_GENERIC_FORMAT)      ? " GENERIC_FORMAT" : "",
           (p->dwFlags & PFD_GENERIC_ACCELERATED) ? " GENERIC_ACCELERATED" : "",
           (p->dwFlags & PFD_SUPPORT_GDI)         ? " SUPPORT_GDI" : "",
           (p->dwFlags & PFD_NEED_PALETTE)        ? " NEED_PALETTE" : "",
           (p->dwFlags & PFD_DRAW_TO_BITMAP)      ? " DRAW_TO_BITMAP" : "",
           (p->dwFlags & PFD_DRAW_TO_WINDOW)      ? "" : " NOT_DRAW_TO_WINDOW");
}

int main(int argc, char **argv) {
    int verbose = argc > 1 && strcmp(argv[1], "-v") == 0;
    DWORD pat[64]; int patn[64], npat = 0;          /* distinct refused dwFlags */
    WNDCLASSA wc; ZeroMemory(&wc, sizeof wc);
    wc.lpfnWndProc = DefWindowProcA; wc.hInstance = GetModuleHandleA(NULL);
    wc.lpszClassName = "fmtsweep";
    RegisterClassA(&wc);

    HWND w0 = CreateWindowExA(0, "fmtsweep", "fmtsweep", WS_OVERLAPPEDWINDOW,
                              0, 0, 64, 64, NULL, NULL, wc.hInstance, NULL);
    HDC d0 = GetDC(w0);
    PIXELFORMATDESCRIPTOR pfd; ZeroMemory(&pfd, sizeof pfd);
    int total = DescribePixelFormat(d0, 1, sizeof pfd, &pfd);
    printf("formats reported by the driver: %d\n", total);
    ReleaseDC(w0, d0); DestroyWindow(w0);

    int ok = 0, fail = 0, ctx = 0, first_ok = 0, first_ctx = 0;
    for (int f = 1; f <= total; f++) {
        HWND w = CreateWindowExA(0, "fmtsweep", "fmtsweep", WS_OVERLAPPEDWINDOW,
                                 0, 0, 64, 64, NULL, NULL, wc.hInstance, NULL);
        if (!w) break;
        HDC d = GetDC(w);
        PIXELFORMATDESCRIPTOR p; ZeroMemory(&p, sizeof p);
        DescribePixelFormat(d, f, sizeof p, &p);
        if (SetPixelFormat(d, f, &p)) {
            ok++;
            if (!first_ok) first_ok = f;
            HGLRC rc = wglCreateContext(d);
            if (rc) { ctx++; if (!first_ctx) first_ctx = f; wglDeleteContext(rc); }
        } else {
            DWORD err = GetLastError();
            fail++;
            if (verbose) {
                show(f, &p, err);
                int k = 0;
                while (k < npat && pat[k] != p.dwFlags) k++;
                if (k == npat && npat < 64) { pat[npat] = p.dwFlags; patn[npat++] = 0; }
                if (k < 64) patn[k]++;
            }
        }
        ReleaseDC(w, d); DestroyWindow(w);
    }
    printf("SetPixelFormat  succeeded on %d / %d formats (first ok: %d)\n", ok, total, first_ok);
    printf("wglCreateContext succeeded on %d formats (first ok: %d)\n", ctx, first_ctx);
    if (verbose)
        for (int k = 0; k < npat; k++)
            printf("refused with dwFlags=0x%08lx: %d format(s)\n", (unsigned long)pat[k], patn[k]);
    if (ok == 0)
        printf("VERDICT: NO format can be set -> the GLX drawable path is broken,\n"
               "         not a bad choice of format. No launch-option workaround exists.\n");
    else if (first_ok != 1)
        printf("VERDICT: format 1 is unusable but %d works -> a workaround may exist.\n", first_ok);
    else
        printf("VERDICT: format 1 works here.\n");
    return 0;
}
