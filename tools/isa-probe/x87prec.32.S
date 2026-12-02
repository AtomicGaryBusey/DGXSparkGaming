/* x87prec.32 — does x87 arithmetic really carry a 64-bit mantissa?
 *
 * WHY THIS EXISTS
 *   Microsoft documents that Prism approximates x87 with 64-bit doubles by default,
 *   and that the per-app "Disable floating point optimization" setting restores full
 *   80-bit precision. On 2026-12-01 the RTX Spark session ran every other x87 probe
 *   in both modes and got identical answers -- because none of them measured
 *   PRECISION, only tag word / TOP / control word. This one does, and its answer
 *   comes from the SDM, not from whichever runtime ran first.
 *
 *   1 + 2^-60 is exact with a 64-bit significand (it sets bit 3) and rounds to 1.0
 *   with a 53-bit one. So:
 *     PC = extended (FINIT default, CW 0x037F): the result keeps bit 3, and
 *                                               (1 + 2^-60) - 1 = 2^-60 exactly
 *     PC = double   (CW 0x027F):                 the sum rounds to 1.0, the
 *                                                difference is +0
 *   A runtime that computes in doubles fails the first block and passes the second.
 *   The second block is the control: it shows the probe itself can produce 0.
 *
 * Rules this file obeys (CLAUDE.md): no .data section (FEX a3-store bug), every
 * constant is written into .bss at runtime, every store to memory goes through
 * %edx. The subtraction is done as x + (-1) because AT&T's reversed fsub/fsubr
 * operand order has fooled better people than this probe's author.
 * Refs: Intel SDM vol.1 8.1.5.2 (precision control), 4.2.2 (extended format).
 */
    .code32
    .section .bss
    .lcomm  k, 16                       /* 2^-60 as an 80-bit value */
    .lcomm  r, 16                       /* 80-bit results land here */
    .lcomm  cw, 4
    .lcomm  buf, 64

    .section .text
    .globl  _start
_start:
    /* 2^-60: significand 0x8000000000000000, biased exponent 16383-60 = 0x3FC3 */
    movl    $0x00000000, k+0
    movl    $0x80000000, k+4
    movw    $0x3fc3, k+8

    /* --- PC = extended (FINIT): 1 + 2^-60 keeps significand bit 3 --------- */
    finit
    fld1
    fldt    k
    faddp                               /* st0 = 1 + 2^-60 */
    fld     %st(0)
    fstpt   r
    movl    $0x4c343650, buf+0          /* "P64L" significand low dword */
    movl    r+0, %edx
    movl    %edx, buf+4
    movl    $0x48343650, buf+8          /* "P64H" significand high dword */
    movl    r+4, %edx
    movl    %edx, buf+12
    fld1
    fchs
    faddp                               /* st0 = (1 + 2^-60) - 1 */
    fstpt   r
    movl    $0x45343644, buf+16         /* "D64E" exponent of the difference */
    movzwl  r+8, %edx
    movl    %edx, buf+20
    movl    $0x48343644, buf+24         /* "D64H" its significand high dword */
    movl    r+4, %edx
    movl    %edx, buf+28

    /* --- PC = double (CW 0x027F): the same sum rounds to exactly 1.0 ------ */
    finit
    movw    $0x027f, cw
    fldcw   cw
    fld1
    fldt    k
    faddp
    fld     %st(0)
    fstpt   r
    movl    $0x4c333550, buf+32         /* "P53L" */
    movl    r+0, %edx
    movl    %edx, buf+36
    movl    $0x48333550, buf+40         /* "P53H" */
    movl    r+4, %edx
    movl    %edx, buf+44
    fld1
    fchs
    faddp
    fstpt   r
    movl    $0x45333544, buf+48         /* "D53E" */
    movzwl  r+8, %edx
    movl    %edx, buf+52

    movl    $4, %eax                    /* write(1, buf, 56) */
    movl    $1, %ebx
    movl    $buf, %ecx
    movl    $56, %edx
    int     $0x80
    movl    $1, %eax                    /* exit(0) */
    xorl    %ebx, %ebx
    int     $0x80
