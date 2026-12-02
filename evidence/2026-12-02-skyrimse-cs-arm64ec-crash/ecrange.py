import struct, sys
p, rvas = sys.argv[1], [int(x,16) for x in sys.argv[2:]]
b = open(p,'rb').read()
pe = struct.unpack_from('<I', b, 0x3c)[0]
nsec = struct.unpack_from('<H', b, pe+6)[0]; optsz = struct.unpack_from('<H', b, pe+20)[0]
opt = pe+24; machine = struct.unpack_from('<H', b, pe+4)[0]
secs = []
for i in range(nsec):
    o = opt+optsz+i*40
    name = b[o:o+8].rstrip(b'\0').decode(); vs, va, rs, ra = struct.unpack_from('<IIII', b, o+8)
    secs.append((name, va, vs, ra, rs))
def off(rva):
    for n,va,vs,ra,rs in secs:
        if va <= rva < va+max(vs,rs): return ra + rva - va, n
lc_rva = struct.unpack_from('<I', b, opt+112+10*8)[0]
lco,_ = off(lc_rva)
chpe = struct.unpack_from('<Q', b, lco+0xC8)[0]
imgbase = struct.unpack_from('<Q', b, opt+24)[0]
co,_ = off(chpe - imgbase)
ver, cr_rva, cr_n = struct.unpack_from('<III', b, co)
cro,_ = off(cr_rva)
ranges = []
for i in range(cr_n):
    s, ln = struct.unpack_from('<II', b, cro+i*8)
    kind = s & 3; s &= ~3
    ranges.append((s, s+ln, {0:'ARM64',1:'ARM64EC',2:'x64'}.get(kind,kind)))
print('machine=%#x chpe_ver=%d ranges=%d' % (machine, ver, cr_n))
for r in rvas:
    k = [x for x in ranges if x[0] <= r < x[1]]
    o, n = off(r)
    print('rva %#x section %s code-range %s bytes %s' % (r, n, k[0][2] if k else 'none', b[o:o+16].hex(' ')))
