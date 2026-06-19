#!/usr/bin/env python3
# Overwrite the CODE BODY of an EXISTING PE export with raw bytes (a tiny return-stub).
# Unlike pe_add_export.py (which APPENDS a new export), this re-points nothing: it finds
# the named export's function RVA, converts it to a file offset, and patches the first
# len(bytes) bytes of that function in place. Used to force Wine user32 stubs such as
# EnableMouseInPointer / GetPointerType to "succeed" so Unity's new Input System commits
# to the WM_POINTER path (the WM_POINTER messages themselves are synthesised at runtime by
# the steam_api64 shim's window subclass). Refuses to touch forwarder exports.
#
#   pe_patch_body.py <pe> <ExportName> <hex-bytes>
# e.g. pe_patch_body.py user32.dll EnableMouseInPointer b801000000c3   (mov eax,1; ret -> TRUE)
import struct, sys

def u16(d,o): return struct.unpack_from('<H',d,o)[0]
def u32(d,o): return struct.unpack_from('<I',d,o)[0]

def main():
    path, name, hexbytes = sys.argv[1], sys.argv[2], sys.argv[3]
    patch = bytes.fromhex(hexbytes)
    with open(path,'rb') as f: d = bytearray(f.read())

    e = u32(d,0x3c); assert d[e:e+4]==b'PE\0\0', "not a PE"
    coff = e+4; nsec = u16(d,coff+2); opt = coff+20; optsize = u16(d,coff+16)
    assert u16(d,opt)==0x20b, "expect PE32+"
    ddir0 = opt+112
    exp_rva = u32(d,ddir0); exp_size = u32(d,ddir0+4)
    assert exp_rva, "no export directory"

    secs=[]
    sectab = opt+optsize
    for i in range(nsec):
        so=sectab+i*40
        va=u32(d,so+12); vsz=u32(d,so+8); ra=u32(d,so+20); rsz=u32(d,so+16)
        secs.append((va,vsz,ra,rsz))
    def rva2off(rva):
        for va,vsz,ra,rsz in secs:
            if va<=rva<va+max(vsz,rsz): return ra+(rva-va)
        return None

    eo=rva2off(exp_rva)
    nnames=u32(d,eo+24)
    ao=rva2off(u32(d,eo+28)); no=rva2off(u32(d,eo+32)); oo=rva2off(u32(d,eo+36))
    target_rva=None
    for i in range(nnames):
        noff=rva2off(u32(d,no+i*4)); end=d.index(b'\0',noff)
        if d[noff:end].decode('latin1')==name:
            ordi=u16(d,oo+i*2); target_rva=u32(d,ao+ordi*4); break
    assert target_rva is not None, f"export {name} not found"
    assert not (exp_rva<=target_rva<exp_rva+exp_size), f"{name} is a forwarder export; refusing to patch"

    foff=rva2off(target_rva)
    old=bytes(d[foff:foff+len(patch)])
    d[foff:foff+len(patch)] = patch
    with open(path,'wb') as f: f.write(d)
    print(f"patched {name} @ rva 0x{target_rva:06x} (off 0x{foff:x}): {old.hex()} -> {patch.hex()}")

if __name__=='__main__': main()
