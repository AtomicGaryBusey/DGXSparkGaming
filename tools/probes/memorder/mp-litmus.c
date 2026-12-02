/* mp-litmus.c — x86-TSO message-passing litmus test as a plain Linux ELF (no Wine).
 *
 * WHY THIS EXISTS
 *   Windows-on-ARM-Tools' prism-memorder.exe, run under Wine + Box64 0.4.4 on an NVIDIA DGX
 *   Spark (2026-12-01), saw the outcome x86-TSO forbids, in every store kind, at
 *   BOX64_DYNAREC_STRONGMEM=0, 1 and 3. The same binary gave 0 under Wine + FEX and under
 *   Microsoft Prism. Evidence: evidence/2026-12-01-dgx-prism-probes-under-wine/.
 *   Box64 documents levels 0-3 as approximations and level 4 as "Mimic x86 TSO", so the
 *   finding is only a Box64 bug if level 4 also fails. A maintainer will not run a Windows
 *   PE under Wine to check that, so this is the same test as a Linux ELF they can run anywhere.
 *
 * THE TEST (message passing, "MP")
 *   writer, for i = 0..N-1:  DATA[i] = 1 (store kind K);            FLAG[i] = 1 (plain mov)
 *   reader, for i = 0..N-1:  spin until FLAG[i] == 1 (plain load);   r = DATA[i] (plain load)
 *   x86-TSO forbids r == 0: stores become visible in program order, and loads are not
 *   reordered with older loads. Each r == 0 is counted as a violation.
 *   Store kinds: mov (32-bit), sse (MOVUPS 16 bytes), x87 (FSTP m64 of 1.0, high dword
 *   checked), string (REP STOSD x4).
 *
 * FENCE MODES (argv[1], default "none"). Each one is a no-op on x86 hardware, where every mode
 *   must give 0. Under a translator they tell WHICH side lost the ordering:
 *     none    the plain test
 *     writer  MFENCE between the DATA and FLAG stores   -> 0 here means store-store was lost
 *     reader  MFENCE between the FLAG and DATA loads    -> 0 here means load-load was lost
 *     both    MFENCE on both sides                      -> should be 0 on any correct MFENCE
 *   (This assumes the translator implements MFENCE as a full barrier. If "both" is non-zero,
 *   suspect that first.)
 *
 * BUILD (on any x86-64 Linux, or cross-compile against an x86 sysroot):
 *   gcc -O2 -pthread -o mp-litmus64 mp-litmus.c
 *   gcc -m32 -O2 -msse2 -pthread -o mp-litmus32 mp-litmus.c
 *     (-msse2: i386 defaults to no SSE and the sse kind clobbers xmm0; -mfpmath stays 387.)
 *   -O2 is deliberate. Compiler reordering is blocked with asm volatile("" ::: "memory") only.
 *   Check with objdump -d that the writer's and reader's hot loops contain no MFENCE or LOCK in
 *   mode "none".
 *
 * RUN:  ./mp-litmus64 [none|writer|reader|both]
 *       BOX64_DYNAREC_STRONGMEM=4 box64 ./mp-litmus64 none
 *   Prints one line per kind and exits 1 if any violation is seen, 0 if none, 2 on setup failure.
 *
 * The shared arrays are heap allocations (64-byte aligned), so DATA and FLAG never share a line.
 */
#define _GNU_SOURCE
#include <pthread.h>
#include <sched.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define N      (1 << 18)
#define ROUNDS 8
#define CBAR() __asm__ __volatile__("" ::: "memory")

static volatile uint32_t *DATA;      /* 4 dwords per i */
static volatile uint32_t *FLAG;      /* 16 dwords per i: one 64-byte line each */
static volatile int go;
static int kind, wfence, rfence;
static long viol;
static int cpuW = -1, cpuR = -1;
static float one4[4] = { 1, 1, 1, 1 };   /* source for the MOVUPS kind */

static inline void mfence(void) { __asm__ __volatile__("mfence" ::: "memory"); }

static void store_data(volatile uint32_t *p)
{
    switch (kind) {
    case 0: *p = 1; break;
    case 1: { __asm__ __volatile__("movups (%1), %%xmm0\n\tmovups %%xmm0, (%0)"
                                   :: "r"(p), "r"(one4) : "xmm0", "memory"); break; }
    case 2: { double one = 1.0;
              __asm__ __volatile__("fldl %1\n\tfstpl %0" : "=m"(*(volatile double *)p) : "m"(one) : "memory"); break; }
    case 3: { void *dst = (void *)p; uintptr_t cnt = 4;
              __asm__ __volatile__("cld\n\trep stosl" : "+D"(dst), "+c"(cnt) : "a"(1u) : "memory"); break; }
    }
}
static uint32_t load_data(volatile uint32_t *p) { return kind == 2 ? p[1] : p[0]; }

static void pin(int cpu)
{
    if (cpu < 0) return;
    cpu_set_t s; CPU_ZERO(&s); CPU_SET(cpu, &s);
    pthread_setaffinity_np(pthread_self(), sizeof s, &s);
}

static void *writer(void *unused)
{
    (void)unused; pin(cpuW);
    while (!go) { }
    for (int i = 0; i < N; i++) {
        store_data(&DATA[i * 4]);
        if (wfence) mfence(); else CBAR();
        FLAG[i * 16] = 1;
    }
    return NULL;
}

static void *reader(void *unused)
{
    (void)unused; pin(cpuR);
    long v = 0;
    go = 1;
    for (int i = 0; i < N; i++) {
        while (FLAG[i * 16] == 0) { }
        if (rfence) mfence(); else CBAR();
        if (load_data(&DATA[i * 4]) == 0) v++;
    }
    viol = v;
    return NULL;
}

int main(int argc, char **argv)
{
    static const char *const names[] = { "mov", "sse", "x87", "string" };
    const char *mode = argc > 1 ? argv[1] : "none";
    if      (!strcmp(mode, "none"))   { }
    else if (!strcmp(mode, "writer")) wfence = 1;
    else if (!strcmp(mode, "reader")) rfence = 1;
    else if (!strcmp(mode, "both"))   wfence = rfence = 1;
    else { fprintf(stderr, "usage: %s [none|writer|reader|both]\n", argv[0]); return 2; }
    setvbuf(stdout, NULL, _IONBF, 0);

    DATA = aligned_alloc(64, (size_t)N * 16);
    FLAG = aligned_alloc(64, (size_t)N * 64);
    if (!DATA || !FLAG) { printf("RESULT: SETUP FAILED (alloc)\n"); return 2; }

    /* two distinct CPUs from our affinity set, skipping the first, as the PE probe does */
    cpu_set_t s; CPU_ZERO(&s);
    if (sched_getaffinity(0, sizeof s, &s) == 0)
        for (int c = 0, seen = 0; c < CPU_SETSIZE; c++)
            if (CPU_ISSET(c, &s)) { if (seen == 2) cpuW = c; if (seen == 3) cpuR = c; seen++; }

    printf("MP litmus (%d-bit ELF), %d iters x %d rounds per kind, fence=%s\n",
           (int)(8 * sizeof(void *)), N, ROUNDS, mode);
    printf("cpus_in_affinity=%d  writer cpu=%d  reader cpu=%d\n", CPU_COUNT(&s), cpuW, cpuR);

    int any = 0;
    for (kind = 0; kind < 4; kind++) {
        long long total = 0;
        for (int r = 0; r < ROUNDS; r++) {
            memset((void *)DATA, 0, (size_t)N * 16);
            memset((void *)FLAG, 0, (size_t)N * 64);
            go = 0; viol = 0;
            pthread_t tw, tr;
            pthread_create(&tw, NULL, writer, NULL);
            pthread_create(&tr, NULL, reader, NULL);
            pthread_join(tr, NULL); pthread_join(tw, NULL);
            total += viol;
        }
        printf("MP %-6s iters=%d violations=%lld %s\n", names[kind], N * ROUNDS, total,
               total ? "<-- x86-TSO forbids this outcome" : "");
        any |= total != 0;
    }
    printf("RESULT: %s\n", any ? "ORDERING LOSS OBSERVED" : "no TSO violation observed");
    return any ? 1 : 0;
}
