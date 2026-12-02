/* prism-memorder.c — does x86 code keep x86's memory ordering under Prism, and which
 * multi-core setting changes that?
 *
 * WHY THIS EXISTS
 *   x86 promises "total store order": if one core stores DATA and then FLAG, any core that sees
 *   the new FLAG must also see the new DATA. ARM64 promises much less, so an x86->ARM64
 *   translator has to add ordering, and Prism lets you trade it away per exe: the emulation
 *   dialog's "Multi-core settings" (Fast / Strict / Very strict / Force single-core =
 *   ARM64BARRIERSX87_SIMD_ATOMIC / ARM64BARRIERSSTRINGSTORES / ARM64SINGLECORESPECIFIC), plus
 *   the Safe/Strict/Very strict presets. A game that publishes data from one thread to another
 *   breaks quietly if ordering is lost. That is exactly the class of intermittent, unreproducible
 *   crash this project keeps meeting. tools/win/Measure-PrismFlagEffects.ps1 found that none of
 *   those flags changes any existing probe's answer, because no existing probe asks an ordering
 *   question. This one does.
 *
 * THE TEST (message passing, "MP")
 *   The writer thread does, for i = 0..N-1:  DATA[i] = 1 (by store kind K);  FLAG[i] = 1 (plain mov)
 *   The reader thread does, for i = 0..N-1:  spin until FLAG[i] == 1;  r = DATA[i]
 *   Under x86-TSO, r == 0 is FORBIDDEN. Every such read is counted as a VIOLATION. The reader
 *   spins on each FLAG, so it runs right behind the writer, which is where a reordering shows.
 *   The data store kinds are separate, because the dialog's levels are described per kind:
 *     mov     plain 32-bit store
 *     sse     16-byte MOVUPS (the probe checks the first dword)
 *     x87     FSTP m64 of 1.0 (the probe checks the high dword, which is nonzero for 1.0)
 *     string  REP STOSD of 4 dwords
 *   Threads are pinned to two different CPUs (masks printed), and the run repeats ROUNDS times.
 *
 * OUTPUT, one line per kind:  MP <kind> iters=<n> violations=<v>  plus the CPU masks.
 *   v == 0 is what x86 requires. v > 0 is a measured ordering loss, not proof of a bug: the Fast
 *   mode is documented as trading strictness for speed. Compare across Prism flags with
 *   tools/win/Measure-PrismFlagEffects.ps1; the counts vary run to run, so compare zero against
 *   non-zero, not one count against another.
 *
 * BUILD (no .data-sensitive code here; ordinary C):
 *   i686-w64-mingw32-gcc-win32   -O2 -msse2 -o prism-memorder32.exe prism-memorder.c
 *   (-msse2 is required: i686 mingw defaults to no SSE, and the MOVUPS kind clobbers xmm0. It
 *   leaves -mfpmath=387, so the x87 kind is unaffected. Measured on the ZGX build, 2026-12-01.)
 *   x86_64-w64-mingw32-gcc-win32 -O2 -o prism-memorder64.exe prism-memorder.c
 *   -O2 is deliberate. The stores and loads are fenced against COMPILER reordering only
 *   (asm volatile "" ::: "memory"), never with mfence/lock, which would hide the very thing
 *   being measured. Verify with objdump that each kind's store instruction is the one named.
 */
#include <windows.h>
#include <stdio.h>
#include <stdint.h>
#include <string.h>

#define N      (1 << 18)          /* iterations per round */
#define ROUNDS 8
#define CBAR() __asm__ __volatile__("" ::: "memory")

/* DATA and FLAG in separate allocations, so they are on different cache lines. Each DATA slot
 * is 16 bytes, so the SSE and string kinds have room. */
static volatile uint32_t *DATA;   /* 4 dwords per i */
static volatile uint32_t *FLAG;   /* 16 dwords per i (64-byte stride: one line each) */
static volatile LONG go, done_w;
static int kind;
static DWORD_PTR maskW, maskR;

static void store_data(volatile uint32_t *p)
{
    switch (kind) {
    case 0: *p = 1; break;
    case 1: { static const float one4[4] = {1, 1, 1, 1};   /* MOVUPS: 16 bytes in one store */
              __asm__ __volatile__("movups (%1), %%xmm0\n\tmovups %%xmm0, (%0)"
                                   :: "r"(p), "r"(one4) : "xmm0", "memory"); break; }
    case 2: { double one = 1.0;                             /* FSTP m64 */
              __asm__ __volatile__("fldl %1\n\tfstpl %0" : "=m"(*(volatile double *)p) : "m"(one) : "memory"); break; }
    case 3: { /* REP STOSD, 4 dwords of 1 */
              void *dst = (void *)p; uintptr_t cnt = 4;
              __asm__ __volatile__("cld\n\trep stosl" : "+D"(dst), "+c"(cnt) : "a"(1u) : "memory"); break; }
    }
}
/* The dword whose zero/non-zero says whether the reader saw the DATA store. */
static uint32_t load_data(volatile uint32_t *p) { return kind == 2 ? p[1] : p[0]; }

static DWORD WINAPI writer(LPVOID unused)
{
    (void)unused;
    while (!go) { }
    for (int i = 0; i < N; i++) {
        store_data(&DATA[i * 4]);
        CBAR();
        FLAG[i * 16] = 1;
    }
    done_w = 1;
    return 0;
}

static LONG viol;
static DWORD WINAPI reader(LPVOID unused)
{
    (void)unused;
    LONG v = 0;
    go = 1;
    for (int i = 0; i < N; i++) {
        while (FLAG[i * 16] == 0) { }
        CBAR();
        if (load_data(&DATA[i * 4]) == 0) v++;
    }
    viol = v;
    return 0;
}

static DWORD_PTR pick_mask(int nth)
{
    DWORD_PTR proc = 0, sys = 0;
    GetProcessAffinityMask(GetCurrentProcess(), &proc, &sys);
    for (int b = 0, seen = 0; b < (int)(8 * sizeof proc); b++)
        if (proc & ((DWORD_PTR)1 << b)) { if (seen++ == nth) return (DWORD_PTR)1 << b; }
    return 0;   /* fewer CPUs than asked for: leave unpinned */
}

int main(void)
{
    static const char *names[] = { "mov", "sse", "x87", "string" };
    setvbuf(stdout, NULL, _IONBF, 0);
    DATA = VirtualAlloc(NULL, (SIZE_T)N * 16, MEM_COMMIT | MEM_RESERVE, PAGE_READWRITE);
    FLAG = VirtualAlloc(NULL, (SIZE_T)N * 64, MEM_COMMIT | MEM_RESERVE, PAGE_READWRITE);
    if (!DATA || !FLAG) { printf("RESULT: SETUP FAILED (VirtualAlloc)\n"); return 2; }

    DWORD_PTR proc = 0, sys = 0;
    GetProcessAffinityMask(GetCurrentProcess(), &proc, &sys);
    SYSTEM_INFO si; GetSystemInfo(&si);
    maskW = pick_mask(2); maskR = pick_mask(3);     /* two distinct CPUs, avoiding CPU 0 */
    printf("MP litmus (%d-bit process), %d iters x %d rounds per kind\n", (int)(8 * sizeof(void *)), N, ROUNDS);
    printf("cpus=%lu  process affinity=0x%llx  writer mask=0x%llx  reader mask=0x%llx\n",
           (unsigned long)si.dwNumberOfProcessors, (unsigned long long)proc,
           (unsigned long long)maskW, (unsigned long long)maskR);

    int any = 0;
    for (kind = 0; kind < 4; kind++) {
        long long total = 0;
        for (int r = 0; r < ROUNDS; r++) {
            memset((void *)DATA, 0, (size_t)N * 16);
            memset((void *)FLAG, 0, (size_t)N * 64);
            go = 0; done_w = 0; viol = 0;
            HANDLE hw = CreateThread(NULL, 0, writer, NULL, CREATE_SUSPENDED, NULL);
            HANDLE hr = CreateThread(NULL, 0, reader, NULL, CREATE_SUSPENDED, NULL);
            if (maskW) SetThreadAffinityMask(hw, maskW);
            if (maskR) SetThreadAffinityMask(hr, maskR);
            ResumeThread(hw); ResumeThread(hr);
            WaitForSingleObject(hr, INFINITE); WaitForSingleObject(hw, INFINITE);
            CloseHandle(hw); CloseHandle(hr);
            total += viol;
        }
        printf("MP %-6s iters=%d violations=%lld %s\n", names[kind], N * ROUNDS, total,
               total ? "<-- x86-TSO forbids this outcome" : "");
        any |= total != 0;
    }
    printf("RESULT: %s\n", any ? "ORDERING LOSS OBSERVED (see kinds above)" : "no TSO violation observed");
    return any ? 1 : 0;
}
