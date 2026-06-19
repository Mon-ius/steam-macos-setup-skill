#!/bin/bash
# Build Wine 11.0 from source as an x86_64 (Rosetta) WoW64 environment for GPTK v4.
#  - x86_64 unix side (matches Apple's x86_64 D3DMetal libs, runs under Rosetta 2)
#  - new WoW64 (--enable-archs=i386,x86_64): one 64-bit host runs 32- & 64-bit PEs
#  - linked against our hand-built x86_64 freetype + gnutls in x86deps/
set -euo pipefail

ROOT="${STEAM_MACOS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)}"
DEPS="$ROOT/x86deps"
WSRC="$ROOT/src/wine-11.0"
DIST="$ROOT/dist/wine-gptk"
BUILD="$ROOT/build/wine-obj"
LOG="$ROOT/build/wine-build.log"
mkdir -p "$BUILD" "$DIST" "$ROOT/build"
: > "$LOG"

# newer bison (keg-only) + brew tools in PATH; mingw cross compilers live here too
export PATH="/opt/homebrew/opt/bison/bin:/opt/homebrew/bin:$PATH"
JOBS=$(sysctl -n hw.ncpu)

log(){ echo "===[ $(date +%H:%M:%S) $* ]===" | tee -a "$LOG"; }

CC_X86="clang -arch x86_64"
CFLAGS_X86="-arch x86_64 -O2 -g -Wno-error"
COMMON_LDFLAGS="-arch x86_64 -L$DEPS/lib -Wl,-rpath,$DEPS/lib"

log "Sanity: pkg-config finds x86_64 freetype/gnutls"
PKG_CONFIG_PATH="$DEPS/lib/pkgconfig" /opt/homebrew/bin/pkg-config --modversion freetype2 gnutls 2>&1 | tee -a "$LOG" || {
  echo "WARN: pkg-config could not find deps yet" | tee -a "$LOG"; }

log "Configuring Wine 11.0 (x86_64 host, WoW64 i386+x86_64)"
cd "$BUILD"
arch -x86_64 /bin/bash -c "
  PATH='/opt/homebrew/opt/bison/bin:/opt/homebrew/bin:$PATH' \
  PKG_CONFIG_PATH='$DEPS/lib/pkgconfig' \
  PKG_CONFIG_LIBDIR='$DEPS/lib/pkgconfig' \
  '$WSRC/configure' \
    --prefix='$DIST' \
    --enable-archs=i386,x86_64 \
    --disable-tests \
    --without-x \
    --with-freetype \
    --with-gnutls \
    --without-oss \
    --without-pulse \
    --without-capi \
    --without-v4l2 \
    CC='$CC_X86' \
    CXX='clang++ -arch x86_64' \
    CFLAGS='$CFLAGS_X86' \
    CPPFLAGS='-I$DEPS/include' \
    LDFLAGS='$COMMON_LDFLAGS' \
    x86_64_CC='x86_64-w64-mingw32-gcc' \
    i386_CC='i686-w64-mingw32-gcc'
" >>"$LOG" 2>&1
echo "configure exit: $?" | tee -a "$LOG"

log "Key configure results (grep)"
/usr/bin/grep -iE "freetype|gnutls|mingw|x86_64-w64|i686-w64|wow64|This is Wine" "$BUILD/config.log" 2>/dev/null | /usr/bin/grep -iE "yes|found|using|target" | head -20 | tee -a "$LOG" || true

log "Building Wine (make -j$JOBS) -- this is the long step"
arch -x86_64 /bin/bash -c "cd '$BUILD' && PATH='/opt/homebrew/opt/bison/bin:/opt/homebrew/bin:$PATH' make -j$JOBS" >>"$LOG" 2>&1
echo "make exit: $?" | tee -a "$LOG"

log "Installing to $DIST"
arch -x86_64 /bin/bash -c "cd '$BUILD' && make install" >>"$LOG" 2>&1
echo "install exit: $?" | tee -a "$LOG"

log "Bundling x86_64 dep dylibs into wine lib + ad-hoc signing"
mkdir -p "$DIST/lib"
cp -a "$DEPS"/lib/*.dylib "$DIST/lib/" 2>/dev/null || true
# ad-hoc sign every Mach-O so Rosetta/macOS will load them after install_name edits
find "$DIST" -type f \( -name "*.dylib" -o -name "*.so" -o -perm -u+x \) 2>/dev/null | while read -r f; do
  if file "$f" 2>/dev/null | /usr/bin/grep -q "Mach-O"; then
    codesign --force -s - "$f" >/dev/null 2>&1 || true
  fi
done

log "Result"
ls -la "$DIST/bin/" 2>/dev/null | /usr/bin/grep -iE "wine" | tee -a "$LOG" || true
if [ -x "$DIST/bin/wine" ]; then
  echo "--- wine --version ---" | tee -a "$LOG"
  WINEDEBUG=-all "$DIST/bin/wine" --version 2>&1 | tee -a "$LOG" || true
fi
log "Wine build script done"
