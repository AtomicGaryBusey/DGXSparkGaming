/* arm64x-export-hook.c — can an x64 process inline-hook the exports of Windows'
 * own graphics DLLs (d3d11, dxgi) under Prism, the way ReShade and OptiScaler do?
 *
 * WHY THIS EXISTS
 *   tools/fex-tests/hook-inline-patch.c ("hook64" in the RTX Spark kit) passed under
 *   Prism on 2026-12-01, and that result does NOT answer this question. It patches
 *   a function inside its OWN exe, which is ordinary x64 code. On Windows on Arm the
 *   system DLLs an x64 game loads are ARM64X images: their exports are reached
 *   through x64 entry stubs ("fast-forward sequences") or thunks into ARM64EC code.
 *   NVIDIA's RTX Spark porting guide says not to patch OS libraries or assume a
 *   given x86 instruction sequence. Every ReShade/OptiScaler route depends on doing
 *   exactly that. This probe settles whether the injection chain can exist on
 *   Windows on Arm at all, before anyone installs ReShade to find out.
 *
 * WHAT IT RECORDS (each line is a result in itself, not just the final verdict)
 *   - process and native machine from IsWow64Process2: proves this ran as an x64
 *     process on an ARM64 host, i.e. under Prism, not natively
 *   - for each export: owning module, its in-memory PE Machine field, the export's
 *     RVA, and the first 32 bytes; then up to 4 jump hops (E9 / EB / FF 25 /
 *     48 FF 25), each with the module it lands in and 32 bytes. Whether x64 code
 *     here sees real x64, a fast-forward sequence or a thunk is the first finding.
 *     A fast-forward sequence (measured on both exports, 2026-12-01) is followed
 *     through its jmp at +9 to the ARM64EC target, which is dumped as bytes and as
 *     ARM64 words but never decoded as x86.
 *   - the hook itself, in three steps, called through the GetProcAddress pointer
 *     (the same address an IAT call uses):
 *       BASE   the real function, called once so Prism has translated and cached it
 *       NOFLUSH  14-byte absolute jmp written WITHOUT FlushInstructionCache. If the
 *                real function still runs, Prism served a stale translation. Caveat:
 *                the VirtualProtect calls around the write may by themselves make Prism
 *                drop its translation, so "HOOKED" here does not prove Prism watches
 *                plain stores to code; "NOT HOOKED" does prove it can miss them.
 *       FLUSH  the same patch followed by FlushInstructionCache, which is what
 *              MinHook-style hookers do. This is the case that decides the question.
 *       RESTORE  the original bytes back + flush; must behave like BASE again
 *   A 14-byte absolute jump (FF 25 00000000 + imm64) is used, not a 5-byte E9,
 *   because system DLLs sit far from the exe and rel32 may not reach. Whether rel32
 *   WOULD reach is printed separately, since some hookers rely on it.
 *
 * SAFETY: only this process's copy-on-write view of the DLLs is touched. The real
 *   calls pass no output pointers that a successful call would fill, apart from one
 *   IDXGIFactory1 that is Released straight away.
 *
 * BUILD (x86-64 mingw, as tools/build-rtx-spark-kit.sh does):
 *   x86_64-w64-mingw32-gcc-win32 -O0 -o arm64x-hook64.exe arm64x-export-hook.c
 * EXIT 0 = FLUSH step hooked both exports and RESTORE recovered;
 *      1 = a hook did not take or did not restore; 2 = could not set up.
 */
#include <windows.h>
#include <stdio.h>
#include <stdint.h>
#include <string.h>

#define P(...) do { printf(__VA_ARGS__); fflush(stdout); } while (0)
#define SENTINEL ((HRESULT)0x1234ABCD)

typedef HRESULT (WINAPI *PFN_D3D11)(void*, int, HMODULE, UINT, const void*, UINT, UINT,
                                    void**, void*, void**);
typedef HRESULT (WINAPI *PFN_DXGI)(const GUID*, void**);
typedef BOOL (WINAPI *PFN_ISWOW64_2)(HANDLE, USHORT*, USHORT*);

/* IID_IDXGIFactory1 {770aae78-f26f-4dba-a829-253c83d1b387}, defined here so the
 * build needs no -ldxguid. */
static const GUID IID_Factory1 =
    {0x770aae78, 0xf26f, 0x4dba, {0xa8, 0x29, 0x25, 0x3c, 0x83, 0xd1, 0xb3, 0x87}};

static volatile LONG hits;
static HRESULT WINAPI fake_d3d11(void *a, int b, HMODULE c, UINT d, const void *e, UINT f,
                                 UINT g, void **h, void *i, void **j)
{ (void)a;(void)b;(void)c;(void)d;(void)e;(void)f;(void)g;(void)h;(void)i;(void)j;
  InterlockedIncrement(&hits); return SENTINEL; }
static HRESULT WINAPI fake_dxgi(const GUID *r, void **pp)
{ (void)r; (void)pp; InterlockedIncrement(&hits); return SENTINEL; }

static const char *machine_name(USHORT m)
{
    switch (m) {
    case 0x014c: return "I386";   case 0x8664: return "AMD64";
    case 0xAA64: return "ARM64";  case 0xA641: return "ARM64EC";
    case 0xA64E: return "ARM64X"; case 0:      return "UNKNOWN(0)";
    default:     return "other";
    }
}

static int readable(const void *p, size_t n)
{
    MEMORY_BASIC_INFORMATION mbi;
    if (!VirtualQuery(p, &mbi, sizeof mbi) || mbi.State != MEM_COMMIT) return 0;
    if (mbi.Protect & (PAGE_NOACCESS | PAGE_GUARD)) return 0;
    return (const char*)p + n <= (const char*)mbi.BaseAddress + mbi.RegionSize;
}

static void where(const void *p, char *out, size_t cap, HMODULE *mod_out)
{
    HMODULE m = NULL;
    out[0] = 0;
    if (GetModuleHandleExA(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS |
                           GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT, (LPCSTR)p, &m) && m) {
        char full[MAX_PATH];
        DWORD n = GetModuleFileNameA(m, full, sizeof full);
        const char *base = full;
        for (DWORD k = 0; k < n; k++) if (full[k] == '\\') base = full + k + 1;
        snprintf(out, cap, "%s+0x%llx", n ? base : "?",
                 (unsigned long long)((const char*)p - (const char*)m));
    } else {
        snprintf(out, cap, "<no module: anonymous/JIT memory>");
    }
    if (mod_out) *mod_out = m;
}

static void dump32(const char *label, const unsigned char *p)
{
    if (!readable(p, 32)) { P("    %-8s <unreadable>\n", label); return; }
    P("    %-8s", label);
    for (int k = 0; k < 32; k++) P(" %02X", p[k]);
    P("\n");
}

static void describe(const char *name, const unsigned char *fn)
{
    char loc[MAX_PATH + 64];
    HMODULE m;
    where(fn, loc, sizeof loc, &m);
    P("  %s @ %p  (%s)\n", name, (const void*)fn, loc);
    if (m) {
        const IMAGE_DOS_HEADER *dos = (const IMAGE_DOS_HEADER*)m;
        const IMAGE_NT_HEADERS *nt = (const IMAGE_NT_HEADERS*)((const char*)m + dos->e_lfanew);
        P("    module PE Machine (in memory) = 0x%04x %s\n",
          nt->FileHeader.Machine, machine_name(nt->FileHeader.Machine));
    }
    dump32("bytes", fn);
    const unsigned char *p = fn;
    for (int hop = 1; hop <= 4 && readable(p, 16); hop++) {
        const unsigned char *next = NULL;
        /* Microsoft's ARM64X fast-forward sequence: mov rax,rsp; mov [rax+20h],rbx;
         * push rbp; pop rbp; jmp rel32. The jmp is at +9, not +0, so the plain
         * first-byte checks below stopped at hop 1 on the 2026-12-01 RTX Spark run.
         * Its target is ARM64EC code: dump it, but do NOT decode it as x86 (ARM64
         * bytes can look like E9/EB/FF25 and would fake further hops). */
        static const unsigned char ffs[9] = {0x48,0x8B,0xC4,0x48,0x89,0x58,0x20,0x55,0x5D};
        if (memcmp(p, ffs, sizeof ffs) == 0 && p[9] == 0xE9) {
            next = p + 14 + *(const int32_t*)(p + 10);
            where(next, loc, sizeof loc, NULL);
            P("    hop %d: fast-forward sequence (jmp at +9) -> %p  (%s)\n", hop, (const void*)next, loc);
            dump32("bytes", next);
            if (readable(next, 16)) {
                const uint32_t *w = (const uint32_t*)next;
                P("    as ARM64 words: %08x %08x %08x %08x  (not decoded as x86; presumed ARM64EC)\n",
                  w[0], w[1], w[2], w[3]);
            }
            return;
        }
        if (p[0] == 0xE9)                     next = p + 5 + *(const int32_t*)(p + 1);
        else if (p[0] == 0xEB)                next = p + 2 + (int8_t)p[1];
        else if (p[0] == 0xFF && p[1] == 0x25) {
            const unsigned char *slot = p + 6 + *(const int32_t*)(p + 2);
            if (readable(slot, 8)) next = *(const unsigned char* const*)slot;
        } else if (p[0] == 0x48 && p[1] == 0xFF && p[2] == 0x25) {
            const unsigned char *slot = p + 7 + *(const int32_t*)(p + 3);
            if (readable(slot, 8)) next = *(const unsigned char* const*)slot;
        }
        if (!next) { P("    hop %d: first instruction is not a jump; stop here\n", hop); return; }
        where(next, loc, sizeof loc, NULL);
        P("    hop %d: -> %p  (%s)\n", hop, (const void*)next, loc);
        dump32("bytes", next);
        p = next;
    }
}

/* Write a 14-byte absolute jump to dst at fn. flush selects FlushInstructionCache. */
static int patch(unsigned char *fn, const void *dst, unsigned char *saved, int flush)
{
    DWORD old = 0, ignore = 0;
    if (!VirtualProtect(fn, 14, PAGE_EXECUTE_READWRITE, &old)) {
        P("    VirtualProtect(RWX) FAILED, GetLastError=%lu\n", GetLastError());
        return 0;
    }
    if (saved) memcpy(saved, fn, 14);
    unsigned char j[14] = {0xFF, 0x25, 0, 0, 0, 0};
    uint64_t a = (uint64_t)(uintptr_t)dst;
    memcpy(j + 6, &a, 8);
    memcpy(fn, j, 14);
    VirtualProtect(fn, 14, old, &ignore);
    if (flush) FlushInstructionCache(GetCurrentProcess(), fn, 14);
    return 1;
}

static int restore(unsigned char *fn, const unsigned char *saved)
{
    DWORD old = 0, ignore = 0;
    if (!VirtualProtect(fn, 14, PAGE_EXECUTE_READWRITE, &old)) return 0;
    memcpy(fn, saved, 14);
    VirtualProtect(fn, 14, old, &ignore);
    FlushInstructionCache(GetCurrentProcess(), fn, 14);
    return 1;
}

static HRESULT call_d3d11(PFN_D3D11 volatile f)
{ return f(NULL, 1 /* D3D_DRIVER_TYPE_HARDWARE */, NULL, 0, NULL, 0, 7 /* SDK */, NULL, NULL, NULL); }

static HRESULT call_dxgi(PFN_DXGI volatile f)
{
    void *fac = NULL;
    HRESULT hr = f(&IID_Factory1, &fac);
    if (hr == S_OK && fac) {                       /* IUnknown::Release is vtable slot 2 */
        typedef ULONG (WINAPI *REL)(void*);
        ((REL)((void**)*(void**)fac)[2])(fac);
    }
    return hr;
}

static const char *verdict(HRESULT got, HRESULT base, LONG hit_delta)
{
    if (got == SENTINEL && hit_delta == 1) return "HOOKED (replacement ran)";
    if (got == base && hit_delta == 0)     return "NOT HOOKED (original ran)";
    return "UNEXPECTED";
}

/* Returns 1 if FLUSH hooked and RESTORE recovered. */
static int run(const char *name, unsigned char *fn, const void *fake, int is_dxgi)
{
    unsigned char saved[14];
    HRESULT base, got;
    LONG h0;
    intptr_t rel = (intptr_t)fake - ((intptr_t)fn + 5);
    P("  rel32 from %s to the replacement: %s (distance 0x%llx)\n", name,
      (rel >= INT32_MIN && rel <= INT32_MAX) ? "WOULD reach" : "would NOT reach",
      (unsigned long long)(rel < 0 ? -rel : rel));

#define CALL() (is_dxgi ? call_dxgi((PFN_DXGI)fn) : call_d3d11((PFN_D3D11)fn))
    base = CALL();
    P("  BASE     hr=0x%08lx\n", (unsigned long)base);
    if (base == SENTINEL) { P("  !! real function returned the sentinel; test invalid\n"); return 0; }

    h0 = hits;
    if (!patch(fn, fake, saved, 0)) return 0;
    got = CALL();
    P("  NOFLUSH  hr=0x%08lx  %s\n", (unsigned long)got, verdict(got, base, hits - h0));
    if (!restore(fn, saved)) { P("  !! restore failed\n"); return 0; }

    h0 = hits;
    if (!patch(fn, fake, NULL, 1)) return 0;
    got = CALL();
    const char *v = verdict(got, base, hits - h0);
    P("  FLUSH    hr=0x%08lx  %s\n", (unsigned long)got, v);
    int hooked = (got == SENTINEL);
    if (!restore(fn, saved)) { P("  !! restore failed\n"); return 0; }

    h0 = hits;
    got = CALL();
    P("  RESTORE  hr=0x%08lx  %s\n", (unsigned long)got,
      (got == base && hits == h0) ? "original back" : "DID NOT RESTORE");
#undef CALL
    return hooked && got == base && hits == h0;
}

int main(void)
{
    P("ARM64X export inline-hook probe (x64 process)\n");
    P("--------------------------------------------------------------\n");
    /* via (void*): silences -Wcast-function-type on the usual GetProcAddress cast */
    PFN_ISWOW64_2 iw2 = (PFN_ISWOW64_2)(void*)GetProcAddress(GetModuleHandleA("kernel32.dll"),
                                                             "IsWow64Process2");
    USHORT pm = 0, nm = 0;
    if (iw2 && iw2(GetCurrentProcess(), &pm, &nm))
        P("IsWow64Process2: process=0x%04x native=0x%04x %s\n", pm, nm, machine_name(nm));
    else
        P("IsWow64Process2: unavailable\n");
    P("(an x64 process reports process=0x0000: it is not WOW64, even under Prism)\n\n");

    HMODULE d3d = LoadLibraryA("d3d11.dll"), dxgi = LoadLibraryA("dxgi.dll");
    unsigned char *f1 = d3d ? (unsigned char*)GetProcAddress(d3d, "D3D11CreateDevice") : NULL;
    unsigned char *f2 = dxgi ? (unsigned char*)GetProcAddress(dxgi, "CreateDXGIFactory1") : NULL;
    if (!f1 || !f2) {
        P("RESULT: SETUP FAILED d3d11=%p D3D11CreateDevice=%p dxgi=%p CreateDXGIFactory1=%p\n",
          (void*)d3d, (void*)f1, (void*)dxgi, (void*)f2);
        return 2;
    }

    P("== what x64 code sees at each export ==\n");
    describe("d3d11!D3D11CreateDevice", f1);
    describe("dxgi!CreateDXGIFactory1", f2);

    P("\n== d3d11!D3D11CreateDevice ==\n");
    int ok1 = run("D3D11CreateDevice", f1, (const void*)fake_d3d11, 0);
    P("\n== dxgi!CreateDXGIFactory1 ==\n");
    int ok2 = run("CreateDXGIFactory1", f2, (const void*)fake_dxgi, 1);

    P("--------------------------------------------------------------\n");
    P("RESULT: %s\n", (ok1 && ok2)
        ? "EXPORT HOOKS WORK - x64 inline patches on d3d11/dxgi take effect and restore"
        : "EXPORT HOOKS DO NOT FULLY WORK - read the FLUSH and RESTORE lines above");
    P("NOFLUSH is informational: real hookers flush, so only FLUSH decides the verdict.\n");
    return (ok1 && ok2) ? 0 : 1;
}
