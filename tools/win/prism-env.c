/* prism-env.c — what an emulated process can see of its environment: CPUs, architecture APIs
 * and which system DLLs it got.
 *
 * WHY THIS EXISTS
 *   Three Prism per-exe options change the process's environment rather than an instruction's
 *   result, so the instruction-level probes cannot see them:
 *   - "Force single-core operation" (ARM64SINGLECORESPECIFIC): does the process lose CPUs, or
 *     only get pinned? Count CPUs as the APIs report them AND as threads actually land
 *     (GetCurrentProcessorNumber).
 *   - "Disable hybrid execution mode" (ARM64CHPEDISABLED, x86 only): CHPE system DLLs are x86
 *     DLLs with embedded ARM64 code. Which files did this process really load, and do they
 *     carry CHPE metadata?
 *   - "Hide x64 emulation capability" (ARM64FORCEX86ONLY, x86 only): CPUID already moved
 *     (long mode hidden). Do the OS APIs agree: IsWow64Process2, GetMachineTypeAttributes?
 *   Several old installers and launchers pick a code path from exactly these answers.
 *
 * OUTPUT: key=value lines, stable from run to run (no addresses), suitable for
 *   tools/win/Measure-PrismFlagEffects.ps1.
 * BUILD:  i686-w64-mingw32-gcc-win32   -O1 -o prism-env32.exe prism-env.c -lpsapi
 *         x86_64-w64-mingw32-gcc-win32 -O1 -o prism-env64.exe prism-env.c -lpsapi
 */
#ifndef _WIN32_WINNT
#define _WIN32_WINNT 0x0A00   /* GetActiveProcessorCount / GetCurrentProcessorNumber declarations */
#endif
#include <windows.h>
#include <psapi.h>
#include <stdio.h>
#include <stdint.h>
#include <string.h>

typedef BOOL (WINAPI *PFN_ISWOW64_2)(HANDLE, USHORT *, USHORT *);
typedef HRESULT (WINAPI *PFN_GMTA)(USHORT, DWORD *);   /* GetMachineTypeAttributes (Win11) */

static volatile LONG stop;
static uint64_t seen_mask;
static DWORD WINAPI spin(LPVOID unused)
{
    (void)unused;
    while (!stop) {
        DWORD n = GetCurrentProcessorNumber();
        /* GCC builtin, not InterlockedOr64: 32-bit mingw does not reliably provide the latter */
        if (n < 64) __atomic_fetch_or(&seen_mask, (uint64_t)1 << n, __ATOMIC_RELAXED);
    }
    return 0;
}

static int popcount64(uint64_t v) { int c = 0; while (v) { v &= v - 1; c++; } return c; }

/* PE Machine of a loaded module, and (for 32-bit images) whether its load config carries a
 * CHPE metadata pointer, which marks a hybrid x86 image with embedded ARM64 code.
 * IMAGE_LOAD_CONFIG_DIRECTORY32.CHPEMetadataPointer is at offset 0x7C (winnt.h layout). */
static void describe_module(const char *label, HMODULE m)
{
    char path[MAX_PATH] = "?";
    if (!m) { printf("module.%s=not loaded\n", label); return; }
    GetModuleFileNameA(m, path, sizeof path);
    const unsigned char *b = (const unsigned char *)m;
    const IMAGE_DOS_HEADER *dos = (const IMAGE_DOS_HEADER *)b;
    const IMAGE_NT_HEADERS *nt = (const IMAGE_NT_HEADERS *)(b + dos->e_lfanew);
    const char *chpe = "n/a (64-bit image)";
#if !defined(_WIN64)
    const IMAGE_DATA_DIRECTORY *lc = &nt->OptionalHeader.DataDirectory[IMAGE_DIRECTORY_ENTRY_LOAD_CONFIG];
    chpe = "no load config";
    if (lc->VirtualAddress && lc->Size >= 4) {
        uint32_t size = *(const uint32_t *)(b + lc->VirtualAddress);
        if (size >= 0x80) {
            uint32_t ptr = *(const uint32_t *)(b + lc->VirtualAddress + 0x7C);
            chpe = ptr ? "CHPE metadata present (hybrid)" : "no CHPE metadata (plain x86)";
        } else chpe = "load config too small for CHPE field";
    }
#endif
    printf("module.%s=%s machine=0x%04x chpe=%s\n", label, path, nt->FileHeader.Machine, chpe);
}

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    printf("bits=%d\n", (int)(8 * sizeof(void *)));

    SYSTEM_INFO si, nsi; GetSystemInfo(&si); GetNativeSystemInfo(&nsi);
    printf("GetSystemInfo.cpus=%lu arch=%u\n", (unsigned long)si.dwNumberOfProcessors, si.wProcessorArchitecture);
    printf("GetNativeSystemInfo.cpus=%lu arch=%u\n", (unsigned long)nsi.dwNumberOfProcessors, nsi.wProcessorArchitecture);
    printf("GetActiveProcessorCount=%lu\n", (unsigned long)GetActiveProcessorCount(ALL_PROCESSOR_GROUPS));
    DWORD_PTR pm = 0, sm = 0; GetProcessAffinityMask(GetCurrentProcess(), &pm, &sm);
    printf("affinity.process.cpus=%d affinity.system.cpus=%d\n", popcount64(pm), popcount64(sm));

    /* Where do threads actually run? 2x the reported CPU count, 300 ms of spinning. */
    int nt = (int)si.dwNumberOfProcessors * 2; if (nt > 64) nt = 64;
    HANDLE th[64];
    for (int i = 0; i < nt; i++) th[i] = CreateThread(NULL, 0, spin, NULL, 0, NULL);
    Sleep(300); stop = 1;
    WaitForMultipleObjects(nt, th, TRUE, INFINITE);
    for (int i = 0; i < nt; i++) CloseHandle(th[i]);
    int landed = popcount64(__atomic_load_n(&seen_mask, __ATOMIC_RELAXED));
    printf("threads.landed.distinct_cpus=%d (of %d threads)\n", landed, nt);   /* varies a little run to run */
    /* The stable form, so a run-to-run wobble (19 vs 20) cannot mask a real collapse to one CPU: */
    printf("threads.landed=%s\n", landed <= 1 ? "ONE cpu" : "several cpus");

    HMODULE k32 = GetModuleHandleA("kernel32.dll");
    PFN_ISWOW64_2 iw2 = (PFN_ISWOW64_2)(void *)GetProcAddress(k32, "IsWow64Process2");
    USHORT pmach = 0, nmach = 0;
    if (iw2 && iw2(GetCurrentProcess(), &pmach, &nmach)) printf("IsWow64Process2.process=0x%04x native=0x%04x\n", pmach, nmach);
    else printf("IsWow64Process2=unavailable\n");
    PFN_GMTA gmta = (PFN_GMTA)(void *)GetProcAddress(k32, "GetMachineTypeAttributes");
    static const USHORT machines[] = { 0x014c, 0x8664, 0xAA64 };
    static const char *mnames[]   = { "I386", "AMD64", "ARM64" };
    for (int i = 0; i < 3; i++) {
        DWORD attr = 0;
        if (gmta && SUCCEEDED(gmta(machines[i], &attr)))
            printf("GetMachineTypeAttributes.%s=0x%lx (user=%d kernel=%d wow64=%d)\n", mnames[i], (unsigned long)attr,
                   !!(attr & 1), !!(attr & 2), !!(attr & 4));
        else printf("GetMachineTypeAttributes.%s=unavailable\n", mnames[i]);
    }

    describe_module("ntdll", GetModuleHandleA("ntdll.dll"));
    describe_module("kernel32", k32);
    describe_module("kernelbase", GetModuleHandleA("kernelbase.dll"));
    describe_module("user32", LoadLibraryA("user32.dll"));
    return 0;
}
