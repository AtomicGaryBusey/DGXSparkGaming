/* prism-smc.c — when x86 code rewrites itself, does Prism run the NEW code or a stale
 * translation, and which emulation setting changes that?
 *
 * WHY THIS EXISTS
 *   A translator caches translated blocks. x86 hardware notices stores to code and runs the new
 *   bytes; a translator has to notice too, or it runs the old ones. Prism's dialog has two
 *   options for exactly this: "Strict self-modifying code support"
 *   (ARM64INTERNALSELFMODRESTRICTED) and "Disable RWX page performance optimization"
 *   (ARM64FASTSELFMODDISABLED). Old games, DRM unpackers, JIT scripting engines and copy
 *   protection all write code. tools/win/arm64x-export-hook.c already showed that a patch
 *   wrapped in VirtualProtect is seen even without FlushInstructionCache. That is the EASY case,
 *   and it is why no existing probe moved under either flag. These are the harder ones.
 *
 * THE CASES (each returns the value an immediate-load instruction actually produced:
 *            NEW = fresh code ran, OLD = a stale translation ran)
 *   A  rwx-cross   Code on a PAGE_EXECUTE_READWRITE page, called 1000x so it is translated and
 *                  hot. Then the immediate is rewritten by a plain store: no VirtualProtect, no
 *                  FlushInstructionCache. Then called once.
 *   B  rwx-flush   As A, then FlushInstructionCache, then called. (Control: must be NEW.)
 *   C  rx-protect  The code is on an RX page. VirtualProtect RW, write, VirtualProtect RX, no
 *                  flush, call. (The hook probe's case; expected NEW.)
 *   D  same-block  The code stores to the immediate of an instruction LATER IN THE SAME BLOCK
 *                  and then falls through to execute it. On x86 hardware the new value is used
 *                  (stores to the prefetch window are snooped, SDM vol.3 sec.8.1.3). A
 *                  translator that translated the whole block first runs the old one. Run cold
 *                  (first execution) and hot (after 1000 warm-up calls that restore OLD first).
 *   x86 hardware answers NEW for every case.
 *
 * OUTPUT, one line per case:  SMC <case> got=0x... NEW|OLD   then a RESULT line.
 * BUILD:  i686-w64-mingw32-gcc-win32   -O1 -o prism-smc32.exe prism-smc.c
 *         x86_64-w64-mingw32-gcc-win32 -O1 -o prism-smc64.exe prism-smc.c
 */
#include <windows.h>
#include <stdio.h>
#include <stdint.h>
#include <string.h>

#define OLDV 0x11111111u
#define NEWV 0x22222222u
typedef uint32_t (*fn_t)(void);

/* "mov eax, imm32 ; ret" = B8 imm32 C3. Returns the offset of imm32. */
static size_t emit_const(unsigned char *p, uint32_t v)
{
    p[0] = 0xB8; memcpy(p + 1, &v, 4); p[5] = 0xC3;
    return 1;
}

/* Same-block self-modification:
 *   store NEWV to [imm of the mov below]   ; 32-bit: C7 05 <abs32> <imm32>
 *                                          ; 64-bit: 48 BA <abs64>  then  C7 02 <imm32>
 *   mov eax, OLDV                          ; B8 <imm32>   <- the target
 *   ret                                    ; C3
 * Returns the offset of the target's imm32. */
static size_t emit_selfmod(unsigned char *p)
{
    size_t o = 0;
#if defined(_WIN64)
    p[o++] = 0x48; p[o++] = 0xBA; size_t abs_at = o; o += 8;        /* mov rdx, imm64 */
    p[o++] = 0xC7; p[o++] = 0x02; uint32_t nv = NEWV; memcpy(p + o, &nv, 4); o += 4; /* mov dword [rdx], NEWV */
    size_t imm = o + 1;
    uint64_t a = (uint64_t)(uintptr_t)(p + imm); memcpy(p + abs_at, &a, 8);
#else
    p[o++] = 0xC7; p[o++] = 0x05; size_t abs_at = o; o += 4;        /* mov dword [abs32], imm32 */
    uint32_t nv = NEWV; memcpy(p + o, &nv, 4); o += 4;
    size_t imm = o + 1;
    uint32_t a = (uint32_t)(uintptr_t)(p + imm); memcpy(p + abs_at, &a, 4);
#endif
    p[o++] = 0xB8; uint32_t ov = OLDV; memcpy(p + o, &ov, 4); o += 4; /* mov eax, OLDV */
    p[o++] = 0xC3;
    return imm;
}

static const char *verdict(uint32_t got) { return got == NEWV ? "NEW" : got == OLDV ? "OLD (stale translation ran)" : "UNEXPECTED"; }
static int bad;
static void report(const char *name, uint32_t got) { printf("SMC %-16s got=0x%08x %s\n", name, got, verdict(got)); if (got != NEWV) bad++; }
static void put32(unsigned char *p, uint32_t v) { *(volatile uint32_t *)p = v; }   /* one plain store */

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    printf("self-modifying code probe (%d-bit process); x86 hardware answers NEW everywhere\n", (int)(8 * sizeof(void *)));
    volatile uint32_t sink = 0;

    /* A + B: RWX page, cross-function patch */
    unsigned char *rwx = VirtualAlloc(NULL, 4096, MEM_COMMIT | MEM_RESERVE, PAGE_EXECUTE_READWRITE);
    if (!rwx) { printf("RESULT: SETUP FAILED (RWX VirtualAlloc %lu)\n", GetLastError()); return 2; }
    size_t imm = emit_const(rwx, OLDV);
    FlushInstructionCache(GetCurrentProcess(), rwx, 16);
    for (int i = 0; i < 1000; i++) sink += ((fn_t)rwx)();
    put32(rwx + imm, NEWV);
    report("A rwx-cross", ((fn_t)rwx)());
    FlushInstructionCache(GetCurrentProcess(), rwx, 16);
    report("B rwx-flush", ((fn_t)rwx)());

    /* C: RX page, VirtualProtect round-trip, no flush */
    unsigned char *rx = VirtualAlloc(NULL, 4096, MEM_COMMIT | MEM_RESERVE, PAGE_READWRITE);
    DWORD old = 0;
    imm = emit_const(rx, OLDV);
    VirtualProtect(rx, 4096, PAGE_EXECUTE_READ, &old);
    FlushInstructionCache(GetCurrentProcess(), rx, 16);
    for (int i = 0; i < 1000; i++) sink += ((fn_t)rx)();
    VirtualProtect(rx, 4096, PAGE_READWRITE, &old);
    put32(rx + imm, NEWV);
    VirtualProtect(rx, 4096, PAGE_EXECUTE_READ, &old);
    report("C rx-protect", ((fn_t)rx)());

    /* D: same-block self-modification, on an RWX page */
    unsigned char *sm = VirtualAlloc(NULL, 4096, MEM_COMMIT | MEM_RESERVE, PAGE_EXECUTE_READWRITE);
    imm = emit_selfmod(sm);
    FlushInstructionCache(GetCurrentProcess(), sm, 64);
    report("D same-block cold", ((fn_t)sm)());           /* first execution ever */
    for (int i = 0; i < 1000; i++) {                       /* warm: restore OLD each time (with a flush,
                                                              so the restore itself is not the question) */
        put32(sm + imm, OLDV); FlushInstructionCache(GetCurrentProcess(), sm, 64);
        sink += ((fn_t)sm)();
    }
    put32(sm + imm, OLDV); FlushInstructionCache(GetCurrentProcess(), sm, 64);
    report("D same-block hot", ((fn_t)sm)());

    printf("RESULT: %s\n", bad ? "STALE CODE RAN in at least one case (see above)" : "fresh code ran in every case");
    (void)sink;
    return bad ? 1 : 0;
}
