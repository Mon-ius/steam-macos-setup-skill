#!/bin/bash
# Static half of the Unity-mouse fix: patch GPTK Wine's builtin user32.dll so the WM_POINTER
# enable/query calls SUCCEED. Unity 6's new Input System calls EnableMouseInPointer(TRUE) at
# input init; under stock Wine it returns "Call not implemented", so Unity commits to a pointer
# path it then never receives messages on -> frozen mouse (notepad's mouse works fine, proving
# winemac.drv delivery is OK; this is purely the WM_POINTER gap). We make:
#   EnableMouseInPointer()      -> TRUE
#   IsMouseInPointerEnabled()   -> TRUE   (added; stock Wine 7.7 doesn't export it)
#   GetPointerType(id,&t)       -> *t = PT_MOUSE(4); TRUE
# The WM_POINTER* messages themselves are synthesised at runtime from WM_MOUSE* by the
# steam_api64 shim's window subclass (see steam_shim_core.c). Rebuilds from the pristine
# .preexport.bak each run so it's idempotent.
set -euo pipefail
ROOT="${STEAM_MACOS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)}"
U32=/Applications/Game\ Porting\ Toolkit.app/Contents/Resources/wine/lib/wine/x86_64-windows/user32.dll
BAK="$U32.preexport.bak"

[ -f "$BAK" ] || { echo "FATAL: stock backup $BAK missing"; exit 1; }
echo "== restore pristine user32 from .preexport.bak =="
cp -p "$BAK" "$U32"

echo "== patch EnableMouseInPointer -> return TRUE (mov eax,1; ret) =="
python3 "$ROOT/scripts/pe_patch_body.py" "$U32" EnableMouseInPointer b801000000c3

echo "== patch GetPointerType -> *type=PT_MOUSE(4); return TRUE =="
# mov dword ptr [rdx],4 ; mov eax,1 ; ret   (arg2 'type*' is in rdx on win64)
python3 "$ROOT/scripts/pe_patch_body.py" "$U32" GetPointerType c70204000000b801000000c3

echo "== add IsMouseInPointerEnabled -> return TRUE (mov eax,1; ret) =="
python3 "$ROOT/scripts/pe_add_export.py" "$U32" IsMouseInPointerEnabled b801000000c3

echo "== verify =="
python3 - "$U32" <<'PY'
import struct,sys
d=open(sys.argv[1],'rb').read()
def u16(o):return struct.unpack_from('<H',d,o)[0]
def u32(o):return struct.unpack_from('<I',d,o)[0]
e=u32(0x3c);coff=e+4;opt=coff+20;optsize=u16(coff+16);nsec=u16(coff+2)
exp_rva=u32(opt+112);exp_size=u32(opt+116)
secs=[]
for i in range(nsec):
    so=opt+optsize+i*40
    secs.append((u32(so+12),u32(so+8),u32(so+20),u32(so+16)))
def r2o(r):
    for va,vsz,ra,rsz in secs:
        if va<=r<va+max(vsz,rsz):return ra+(r-va)
eo=r2o(exp_rva);nn=u32(eo+24)
ao=r2o(u32(eo+28));no=r2o(u32(eo+32));oo=r2o(u32(eo+36))
want={'EnableMouseInPointer','IsMouseInPointerEnabled','GetPointerType'}
for i in range(nn):
    noff=r2o(u32(no+i*4));end=d.index(b'\0',noff);nm=d[noff:end].decode('latin1')
    if nm in want:
        ordi=u16(oo+i*2);frva=u32(ao+ordi*4);foff=r2o(frva)
        print(f"  {nm:24s} rva=0x{frva:06x} body={d[foff:foff+12].hex()}")
PY
echo "DONE. user32 patched in place (pristine copy at .preexport.bak)."
