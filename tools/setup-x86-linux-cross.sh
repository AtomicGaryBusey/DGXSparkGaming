#!/usr/bin/env bash
# setup-x86-linux-cross.sh — x86-64 and i686 LINUX cross-compilers, without touching the system.
#
# WHY THIS EXISTS
#   An upstream report to a translator (Box64, FEX) needs a reproducer the maintainer can
#   run: a plain x86 Linux ELF, not a Windows PE under Wine. This box had no way to build
#   one. FEX's RootFS has x86 binutils but no x86 gcc, so `FEXBash -c gcc` silently falls
#   through to the HOST aarch64 gcc (found 2026-12-01: "unknown register name 'xmm0'" on a
#   64-bit build), and the RootFS carries no glibc headers or crt files. mingw only makes PEs.
#   Ubuntu ships native arm64 cross compilers for both x86 targets; this unpacks them, with
#   their glibc dev packages, into a local prefix like tools/setup-mingw.sh does: Ubuntu's
#   own archive, no sudo, nothing installed system-wide, trivially deletable.
#
# Usage:  tools/setup-x86-linux-cross.sh [prefix]     (default ~/dgx-gaming-work/x86-linux-cross)
#         <prefix>/bin/x86-64-gcc -O2 -pthread -o p64 p.c
#         <prefix>/bin/i686-gcc   -O2 -msse2 -pthread -o p32 p.c
#   Use the <prefix>/bin wrappers, not root/usr/bin directly: the cross binutils load
#   libbfd-2.42-*.so from root/usr/lib/aarch64-linux-gnu, which a local unpack does not put
#   on the loader path ("libbfd-2.42-amd64.so: cannot open shared object file"), and they
#   pass --sysroot, because glibc's libc.so linker script names /usr/<triple>/lib/... absolutely.
#   Run the result with an explicit translator (box64 ./p64, FEX ./p64); see run-both.sh.
set -euo pipefail
PREFIX="${1:-$HOME/dgx-gaming-work/x86-linux-cross}"
PKGS=(gcc-13-x86-64-linux-gnu cpp-13-x86-64-linux-gnu gcc-13-x86-64-linux-gnu-base
      binutils-x86-64-linux-gnu libgcc-13-dev-amd64-cross libgcc-s1-amd64-cross
      libc6-amd64-cross libc6-dev-amd64-cross linux-libc-dev-amd64-cross
      libatomic1-amd64-cross libquadmath0-amd64-cross libasan8-amd64-cross
      libtsan2-amd64-cross liblsan0-amd64-cross libubsan1-amd64-cross libhwasan0-amd64-cross
      libitm1-amd64-cross libgomp1-amd64-cross
      gcc-13-i686-linux-gnu cpp-13-i686-linux-gnu gcc-13-i686-linux-gnu-base
      binutils-i686-linux-gnu libgcc-13-dev-i386-cross libgcc-s1-i386-cross
      libc6-i386-cross libc6-dev-i386-cross linux-libc-dev-i386-cross
      libatomic1-i386-cross libquadmath0-i386-cross libasan8-i386-cross
      libubsan1-i386-cross libitm1-i386-cross libgomp1-i386-cross)
mkdir -p "$PREFIX/debs" "$PREFIX/root"
if [ -x "$PREFIX/bin/x86-64-gcc" ] && [ -x "$PREFIX/bin/i686-gcc" ]; then
  echo "==> already present at $PREFIX"; exit 0
fi
echo "==> downloading ${#PKGS[@]} packages from Ubuntu's archive"
( cd "$PREFIX/debs" && apt-get download "${PKGS[@]}" ) || {
  echo "!! apt-get download failed; a package name may differ on this release (apt-cache search -n 'amd64-cross')"; exit 1; }
echo "==> unpacking locally (no sudo, no system change)"
for f in "$PREFIX"/debs/*.deb; do dpkg -x "$f" "$PREFIX/root"; done
mkdir -p "$PREFIX/bin"
for t in x86_64:x86-64 i686:i686; do
  tri=${t%%:*}; name=${t##*:}
  printf '#!/bin/sh\nLD_LIBRARY_PATH="%s/root/usr/lib/aarch64-linux-gnu${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" exec "%s/root/usr/bin/%s-linux-gnu-gcc-13" --sysroot="%s/root" "$@"\n' \
    "$PREFIX" "$PREFIX" "$tri" "$PREFIX" > "$PREFIX/bin/$name-gcc"
  chmod +x "$PREFIX/bin/$name-gcc"
done
fail=0
for t in x86_64 i686; do
  cc="$PREFIX/bin/$( [ $t = x86_64 ] && echo x86-64 || echo i686 )-gcc"
  printf '#include <stdio.h>\n#include <pthread.h>\nint main(void){puts("ok");return 0;}\n' > "$PREFIX/t.c"
  if "$cc" -O2 -pthread -o "$PREFIX/t-$t" "$PREFIX/t.c" 2> "$PREFIX/t-$t.err"; then
    echo "==> $t: $("$cc" --version | head -1)  ($(file -b "$PREFIX/t-$t" | cut -d, -f1-2))"
  else echo "!! $t: test compile FAILED, see $PREFIX/t-$t.err"; fail=1; fi
done
exit $fail
