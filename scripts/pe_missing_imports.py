#!/usr/bin/env python3
# Cross-check which functions an importer PE pulls from given DLLs against what those
# DLLs (GPTK Wine 7.7 builtins) actually export. Anything imported-but-not-exported is
# what Wine's loader binds to an abort-stub ("Call from X to unimplemented function").
import struct, sys, os

def rd(b, off, n): return b[off:off+n]
def u16(b, o): return struct.unpack_from('<H', b, o)[0]
def u32(b, o): return struct.unpack_from('<I', b, o)[0]
def u64(b, o): return struct.unpack_from('<Q', b, o)[0]

class PE:
    def __init__(self, path):
        self.path = path
        with open(path, 'rb') as f: self.d = f.read()
        d = self.d
        e_lfanew = u32(d, 0x3c)
        assert d[e_lfanew:e_lfanew+4] == b'PE\0\0', 'not PE'
        coff = e_lfanew + 4
        self.machine = u16(d, coff)
        nsec = u16(d, coff+2)
        opt = coff + 20
        self.magic = u16(d, opt)
        self.is64 = self.magic == 0x20b
        ddir_off = opt + (112 if self.is64 else 96)
        self.numdd = u32(d, opt + (108 if self.is64 else 92))
        self.ddir = []
        for i in range(self.numdd):
            self.ddir.append((u32(d, ddir_off+i*8), u32(d, ddir_off+i*8+4)))
        sec_off = opt + u16(d, coff+16)  # opt header size
        self.secs = []
        for i in range(nsec):
            so = sec_off + i*40
            name = d[so:so+8].rstrip(b'\0').decode('latin1')
            vsize = u32(d, so+8); vaddr = u32(d, so+12)
            rsize = u32(d, so+16); raw = u32(d, so+20)
            self.secs.append((name, vaddr, vsize, raw, rsize))
    def rva2off(self, rva):
        for name, va, vs, raw, rs in self.secs:
            if va <= rva < va + max(vs, rs):
                return raw + (rva - va)
        return None
    def cstr(self, rva):
        o = self.rva2off(rva)
        if o is None: return None
        e = self.d.index(b'\0', o)
        return self.d[o:e].decode('latin1')
    def exports(self):
        rva, size = self.ddir[0]
        if not rva: return set(), None
        o = self.rva2off(rva)
        nfun = u32(self.d, o+0x14); nnames = u32(self.d, o+0x18)
        names_rva = u32(self.d, o+0x20)
        no = self.rva2off(names_rva)
        names = set()
        for i in range(nnames):
            nrva = u32(self.d, no+i*4)
            s = self.cstr(nrva)
            if s: names.add(s)
        return names, (rva, size, nfun, nnames)
    def imports(self):
        rva, size = self.ddir[1]
        if not rva: return {}
        o = self.rva2off(rva)
        out = {}
        i = 0
        while True:
            ent = o + i*20
            oft = u32(self.d, ent); name_rva = u32(self.d, ent+12); ft = u32(self.d, ent+16)
            if oft == 0 and name_rva == 0 and ft == 0: break
            dll = self.cstr(name_rva)
            thunk_rva = oft if oft else ft
            to = self.rva2off(thunk_rva)
            funcs = []
            j = 0
            while True:
                val = u64(self.d, to+j*8) if self.is64 else u32(self.d, to+j*4)
                if val == 0: break
                ordbit = (1 << 63) if self.is64 else (1 << 31)
                if val & ordbit:
                    funcs.append(('#%d' % (val & 0xffff)))
                else:
                    # thunk -> IMAGE_IMPORT_BY_NAME: WORD Hint, then the name string
                    nm = self.cstr((val & 0x7fffffff) + 2)
                    funcs.append(nm)
                j += 1
            out.setdefault(dll.lower(), []).extend(funcs)
            i += 1
        return out

GPTK = "/Applications/Game Porting Toolkit.app/Contents/Resources/wine/lib/wine/x86_64-windows"
importer = sys.argv[1]
imp = PE(importer)
imports = imp.imports()
print("== %s imports from these DLLs ==" % os.path.basename(importer))
for dll in sorted(imports):
    print("  %s: %d funcs" % (dll, len(imports[dll])))

# For each DLL that exists as a GPTK builtin, find imported-but-not-exported
print("\n== MISSING (imported but not exported by GPTK builtin) ==")
any_missing = False
for dll in sorted(imports):
    p = os.path.join(GPTK, dll)
    if not os.path.exists(p):
        # try case-insensitive
        cand = [f for f in os.listdir(GPTK) if f.lower() == dll]
        if cand: p = os.path.join(GPTK, cand[0])
        else:
            continue
    try:
        exp, meta = PE(p).exports()
    except Exception as e:
        print("  (could not parse %s: %s)" % (dll, e)); continue
    missing = [f for f in imports[dll] if not f.startswith('#') and f not in exp]
    if missing:
        any_missing = True
        print("  %s (exports=%d): MISSING %d:" % (dll, len(exp), len(missing)))
        for m in sorted(missing):
            print("      %s" % m)
if not any_missing:
    print("  (none)")
