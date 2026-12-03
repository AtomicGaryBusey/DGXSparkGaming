import re, sys
b=open(sys.argv[1],'rb').read()
def pkglen(b,i):
    lead=b[i]; n=lead>>6
    if n==0: return lead&0x3f, 1
    v=lead&0x0f
    for k in range(n): v|=b[i+1+k]<<(4+8*k)
    return v, n+1
devs=[]
for m in re.finditer(re.escape(b'\x5b\x82'),b):
    i=m.start()+2
    try:
        L,nb=pkglen(b,i); name=b[i+nb:i+nb+4]
        if len(name)==4 and all(48<=c<=90 or c==95 for c in name): devs.append((m.start(), m.start()+2+L, name.decode()))
    except IndexError: pass
for m in re.finditer(re.escape(b'\x10'),b):
    i=m.start()+1
    try:
        L,nb=pkglen(b,i); s=b[i+nb:i+nb+16]
        if s[:1] in (b'\x5c',b'^'):
            txt=''.join(chr(c) if 32<c<127 else '.' for c in s)
            if m.start()+1+L<=len(b): devs.append((m.start(), m.start()+1+L, 'Scope '+txt))
    except IndexError: pass
for pat in [b'usb4-host-interface', b'USB4_Right_P0',b'USB4_Right_P1',b'USB4_Left_P0',b'USB4_Left_P1', b'DmaProperty']:
    for m in re.finditer(pat,b):
        off=m.start()
        enc=sorted(d for d in devs if d[0]<off<d[1])
        nxt=b[m.end()+1:m.end()+12]
        print(pat.decode()[:20].ljust(20), hex(off).ljust(7), ' > '.join(d[2] for d in enc), '| next:', ''.join(chr(c) if 32<c<127 else '.' for c in nxt))
