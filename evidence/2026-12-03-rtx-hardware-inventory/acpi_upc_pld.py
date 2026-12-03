import re, sys
def pkglen(b,i):
    lead=b[i]; n=lead>>6
    if n==0: return lead&0x3f, 1
    v=lead&0x0f
    for k in range(n): v|=b[i+1+k]<<(4+8*k)
    return v, n+1
def bits(buf,start,n): 
    v=int.from_bytes(buf,'little'); return (v>>start)&((1<<n)-1)
PANEL=['top','bottom','left','right','front','back','unknown','?']
SHAPE=['round','oval','square','vrect','hrect','vtrap','htrap','unknown','chamfered','?']
UPC={0:'Type-A',3:'USB-C?',8:'?',9:'Type-C USB2 only',0x0a:'Type-C USB2+SS w/ switch',0x0b:'Type-C USB2+SS no switch',0xff:'proprietary'}
for fn in sys.argv[1:]:
    b=open(fn,'rb').read()
    scopes=[]
    for op in (b'\x10',b'\x5b\x82'):
        for m in re.finditer(re.escape(op),b):
            i=m.start()+len(op)
            try:
                L,nb=pkglen(b,i); s=b[i+nb:i+nb+24]
                txt=''.join(chr(c) if 32<c<127 else '.' for c in s)
                if (op==b'\x10' and s[:1] in (b'\x5c',b'^')) or (op!=b'\x10' and re.match(r'[A-Z_][A-Z0-9_]{3}',txt)):
                    scopes.append((m.start(), m.start()+len(op)+L, txt[:22] if op==b'\x10' else 'Dev '+txt[:4]))
            except IndexError: pass
    for m in re.finditer(b'_PLD',b):
        j=m.end()
        k=b.find(b'\x11',j,j+12)   # BufferOp
        if k<0: continue
        L,nb=pkglen(b,k+1); p=k+1+nb
        # BufferSize then ByteList
        if b[p]==0x0a: p+=2
        elif b[p]==0x0b: p+=3
        else: p+=1
        buf=b[p:p+16]
        enc=' > '.join(s[2] for s in sorted(x for x in scopes if x[0]<m.start()<x[1]))
        print(f'{fn} {enc:60} visible={bits(buf,64,1)} dock={bits(buf,65,1)} lid={bits(buf,66,1)} panel={PANEL[bits(buf,67,3)]} vpos={bits(buf,70,2)} hpos={bits(buf,72,2)} shape={SHAPE[min(bits(buf,74,4),9)]} grp={bits(buf,86,8)} pos={bits(buf,79,7) if False else bits(buf,87-1,0)} grouppos={bits(buf,95,8)}')
    for m in re.finditer(b'_UPC',b):
        j=m.end(); seg=b[j:j+14]
        enc=' > '.join(s[2] for s in sorted(x for x in scopes if x[0]<m.start()<x[1]))
        print(f'{fn} {enc:60} _UPC raw={seg.hex()}')
