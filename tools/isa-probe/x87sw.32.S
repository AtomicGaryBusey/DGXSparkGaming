/* x87sw.32 — are the x87 STATUS FLAGS right: condition codes and exception bits?
 *
 * WHY THIS EXISTS
 *   NVIDIA's RTX Spark porting guide warns that emulated x87 may lack "correct status
 *   flags". Compilers branch on C0/C2/C3 after FCOM/FUCOM (FNSTSW AX; SAHF), so a
 *   wrong condition code is a wrong branch in ordinary game code, with no fault to
 *   catch. The exception bits are what an engine's FPU sanity check reads. The
 *   RTX Spark session proposed this on 2026-12-01 after every other x87 probe came
 *   back identical across Prism's modes.
 *
 *   All exceptions stay MASKED (FINIT, CW 0x037F), so nothing traps: the SDM's
 *   masked responses (QNaN for 0/0, infinity for 1/0) apply and only the sticky
 *   flags record what happened.
 *
 * Rules (CLAUDE.md): no .data, constants written into .bss at runtime, stores via
 * %edx. Divisions use the MEMORY form (fdivs m32), whose operand order is not
 * reversed in AT&T syntax, unlike the register forms.
 * Refs: Intel SDM vol.1 8.1.3 (condition codes), 8.1.3.4 / table 8-6 (FCOM results),
 *       8.4 (exception flags), vol.2 FST (C1 = rounded up).
 */
    .code32
    .section .bss
    .lcomm  zf, 4                       /* 0.0f -- .bss is zero-filled */
    .lcomm  three, 4                    /* 3.0f, written at runtime */
    .lcomm  f32, 4
    .lcomm  buf, 72

    .section .text
    .globl  _start
_start:
    movl    $0x40400000, three

    /* --- condition codes, SW & 0x4700 (C3 C2 C0) ----------------------- */
    finit                               /* equal: C3 */
    fld1
    fld1
    fcompp
    fnstsw  %ax
    andl    $0x4700, %eax
    movl    %eax, %edx
    movl    $0x20514543, buf+0          /* "CEQ " */
    movl    %edx, buf+4

    finit                               /* st0=0 < st1=1: C0 */
    fld1
    fldz
    fcom    %st(1)
    fnstsw  %ax
    andl    $0x4700, %eax
    movl    %eax, %edx
    movl    $0x20544c43, buf+8          /* "CLT " */
    movl    %edx, buf+12

    finit                               /* st0=1 > st1=0: none */
    fldz
    fld1
    fcom    %st(1)
    fnstsw  %ax
    andl    $0x4700, %eax
    movl    %eax, %edx
    movl    $0x20544743, buf+16         /* "CGT " */
    movl    %edx, buf+20

    finit                               /* unordered (QNaN): C3 C2 C0 */
    fldz
    fdivs   zf                          /* 0/0 -> QNaN (masked IE) */
    fld1
    fucom   %st(1)
    fnstsw  %ax
    andl    $0x4700, %eax
    movl    %eax, %edx
    movl    $0x204e5543, buf+24         /* "CUN " */
    movl    %edx, buf+28

    /* --- sticky exception flags, SW & 0x3F, one cause each ------------- */
    finit
    fldz
    fdivs   zf                          /* 0/0: invalid only */
    fnstsw  %ax
    andl    $0x3f, %eax
    movl    %eax, %edx
    movl    $0x20454945, buf+32         /* "EIE " */
    movl    %edx, buf+36

    finit
    fld1
    fdivs   zf                          /* 1/0: zero-divide only */
    fnstsw  %ax
    andl    $0x3f, %eax
    movl    %eax, %edx
    movl    $0x20455a45, buf+40         /* "EZE " */
    movl    %edx, buf+44

    finit
    fld1
    fdivs   three                       /* 1/3: inexact only */
    fnstsw  %ax
    andl    $0x3f, %eax
    movl    %eax, %edx
    movl    $0x20455045, buf+48         /* "EPE " */
    movl    %edx, buf+52

    finit                               /* exact op raises nothing */
    fld1
    fld1
    faddp
    fnstsw  %ax
    andl    $0x3f, %eax
    movl    %eax, %edx
    movl    $0x454e4f4e, buf+56         /* "NONE" */
    movl    %edx, buf+60

    /* --- C1 after an inexact store: pi -> float rounds UP (0x40490FDB) -- */
    finit
    fldpi
    fstps   f32
    fnstsw  %ax
    andl    $0x0200, %eax
    movl    %eax, %edx
    movl    $0x31435550, buf+64         /* "PUC1" */
    movl    %edx, buf+68

    movl    $4, %eax                    /* write(1, buf, 72) */
    movl    $1, %ebx
    movl    $buf, %ecx
    movl    $72, %edx
    int     $0x80
    movl    $1, %eax                    /* exit(0) */
    xorl    %ebx, %ebx
    int     $0x80
