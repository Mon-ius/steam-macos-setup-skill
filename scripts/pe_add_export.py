#!/usr/bin/env python3
# Add a single real export to a PE by appending a new section that contains the tiny
# function body plus rebuilt Export Address/Name/NameOrdinal arrays (names kept sorted
# so the loader's binary search still works). The original export-directory HEADER is
# patched in place to point its three arrays at the new section. Existing exports are
# preserved byte-for-byte (their name strings stay where they are; only the array
# pointers move). A .bak backup is written next to the target.
#
#   pe_add_export.py <pe> <ExportName> <hex-bytes-of-function>
# e.g. pe_add_export.py user32.dll IsMouseInPointerEnabled 31c0c3      (xor eax,eax; ret)
import struct, sys, os, shutil

def u16(b,o): return struct.unpack_from('<H',b,o)[0]
def u32(b,o): return struct.unpack_from('<I',b,o)[0]
def align(v,a): return (v + a - 1) & ~(a - 1)

def main():
    path, name, hexbytes = sys.argv[1], sys.argv[2], sys.argv[3]
    func_code = bytes.fromhex(hexbytes)
    with open(path,'rb') as f: d = bytearray(f.read())

    e = u32(d,0x3c)
    assert d[e:e+4]==b'PE\0\0'
    coff = e+4
    nsec = u16(d, coff+2)
    opt = coff+20
    optsize = u16(d, coff+16)
    magic = u16(d, opt); is64 = magic==0x20b
    assert is64, "expect PE32+"
    sect_align = u32(d, opt+32)
    file_align = u32(d, opt+36)
    sizeofimage_off = opt+56
    sizeofheaders = u32(d, opt+60)
    numdd = u32(d, opt+108)
    ddir0 = opt+112  # first data directory (export)
    exp_rva = u32(d, ddir0); exp_size = u32(d, ddir0+4)
    assert exp_rva, "no export directory"

    sectab = opt + optsize
    secs = []
    for i in range(nsec):
        so = sectab + i*40
        secs.append(dict(off=so, name=d[so:so+8], vsize=u32(d,so+8), vaddr=u32(d,so+12),
                         rsize=u32(d,so+16), praw=u32(d,so+20), chars=u32(d,so+36)))
    def rva2off(rva):
        for s in secs:
            if s['vaddr'] <= rva < s['vaddr'] + max(s['vsize'], s['rsize']):
                return s['praw'] + (rva - s['vaddr'])
        raise ValueError("rva %x not mapped" % rva)
    def cstr(rva):
        o = rva2off(rva); ee = d.index(b'\0', o); return d[o:ee]

    expo = rva2off(exp_rva)
    base   = u32(d, expo+16)
    nfun   = u32(d, expo+20)
    nnames = u32(d, expo+24)
    eat_rva= u32(d, expo+28)
    nam_rva= u32(d, expo+32)
    ord_rva= u32(d, expo+36)
    eo, no, oo = rva2off(eat_rva), rva2off(nam_rva), rva2off(ord_rva)
    eat = [u32(d, eo+i*4) for i in range(nfun)]
    name_rvas = [u32(d, no+i*4) for i in range(nnames)]
    ords = [u16(d, oo+i*2) for i in range(nnames)]
    names = [bytes(cstr(r)) for r in name_rvas]
    nm = name.encode()
    assert nm not in names, "%s already exported" % name

    # --- build new section blob ---
    new_vaddr = align(max(s['vaddr'] + max(s['vsize'],1) for s in secs), sect_align)
    blob = bytearray()
    def put(b):
        off = len(blob); blob.extend(b); return off
    def pad(a):
        while len(blob) % a: blob.append(0)
    # function code
    func_off = put(func_code); pad(8)
    func_rva = new_vaddr + func_off
    new_eat_index = nfun                      # 0-based slot in EAT
    new_ordinal_field = new_eat_index         # AddressOfNameOrdinals stores EAT index
    # new name string
    pad(2)
    nmstr_off = put(nm + b'\0')
    nmstr_rva = new_vaddr + nmstr_off
    # merged + sorted name list (Windows/Wine compare exported names with strcmp = byte order)
    entries = list(zip(names, name_rvas, ords)) + [(nm, nmstr_rva, new_ordinal_field)]
    entries.sort(key=lambda t: t[0])
    pad(4)
    new_eat_off = put(b''.join(struct.pack('<I', v) for v in eat) + struct.pack('<I', func_rva))
    new_nam_off = put(b''.join(struct.pack('<I', t[1]) for t in entries))
    new_ord_off = put(b''.join(struct.pack('<H', t[2]) for t in entries))
    new_eat_rva = new_vaddr + new_eat_off
    new_nam_rva = new_vaddr + new_nam_off
    new_ord_rva = new_vaddr + new_ord_off

    # --- ensure room for one more section header ---
    new_sechdr_off = sectab + nsec*40
    if new_sechdr_off + 40 > sizeofheaders:
        raise SystemExit("no room for new section header (%x+40 > SizeOfHeaders %x)" % (new_sechdr_off, sizeofheaders))

    # --- append raw data ---
    praw = align(len(d), file_align)
    d.extend(b'\0' * (praw - len(d)))
    rsize = align(len(blob), file_align)
    d.extend(blob); d.extend(b'\0' * (rsize - len(blob)))

    # --- write the new section header ---
    hdr = bytearray(40)
    hdr[0:8] = b'.addexp\0'
    struct.pack_into('<I', hdr, 8,  len(blob))      # VirtualSize
    struct.pack_into('<I', hdr, 12, new_vaddr)      # VirtualAddress
    struct.pack_into('<I', hdr, 16, rsize)          # SizeOfRawData
    struct.pack_into('<I', hdr, 20, praw)           # PointerToRawData
    struct.pack_into('<I', hdr, 36, 0x60000060)     # CODE|EXECUTE|READ|INITDATA
    d[new_sechdr_off:new_sechdr_off+40] = hdr

    # --- patch headers ---
    struct.pack_into('<H', d, coff+2, nsec+1)                       # NumberOfSections
    struct.pack_into('<I', d, sizeofimage_off, align(new_vaddr+len(blob), sect_align))
    # patch export directory header in place
    struct.pack_into('<I', d, expo+20, nfun+1)
    struct.pack_into('<I', d, expo+24, nnames+1)
    struct.pack_into('<I', d, expo+28, new_eat_rva)
    struct.pack_into('<I', d, expo+32, new_nam_rva)
    struct.pack_into('<I', d, expo+36, new_ord_rva)

    bak = path + '.preexport.bak'
    if not os.path.exists(bak): shutil.copy2(path, bak)
    with open(path,'wb') as f: f.write(d)
    print("OK: added %s @ rva %#x (ord %d), new section .addexp @ rva %#x raw %#x size %d" % (
        name, func_rva, base+new_eat_index, new_vaddr, praw, len(blob)))
    print("    backup: %s" % bak)

main()
