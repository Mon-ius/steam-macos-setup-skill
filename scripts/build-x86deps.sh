#!/bin/bash
# Build minimal x86_64 runtime dependencies for an x86_64 (Rosetta) Wine build.
# No sudo, no Homebrew bottles. Everything compiled as x86_64 under Rosetta 2.
# Output prefix: $DEPS  (freetype + gnutls TLS chain)
set -euo pipefail

ROOT="${STEAM_MACOS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)}"
DEPS="$ROOT/x86deps"
SRC="$ROOT/src/deps"
LOG="$ROOT/build/deps-build.log"
mkdir -p "$DEPS" "$SRC" "$ROOT/build"

# x86_64 native build environment (run the whole thing under arch -x86_64 so
# config.guess reports x86_64-apple-darwin -> clean native build, run-tests OK).
export CC="clang -arch x86_64"
export CXX="clang++ -arch x86_64"
export CFLAGS="-arch x86_64 -O2 -I$DEPS/include"
export CXXFLAGS="-arch x86_64 -O2 -I$DEPS/include"
export CPPFLAGS="-I$DEPS/include"
export LDFLAGS="-arch x86_64 -L$DEPS/lib"
export PKG_CONFIG_PATH="$DEPS/lib/pkgconfig"
# Replace pkgconf's default search path entirely so it can NEVER pull arm64
# Homebrew libs (zstd/brotli/etc.) into our x86_64 link line.
export PKG_CONFIG_LIBDIR="$DEPS/lib/pkgconfig"
export PATH="/opt/homebrew/opt/pkgconf/bin:$PATH"
JOBS=$(sysctl -n hw.ncpu)

log(){ echo "===[ $* ]===" | tee -a "$LOG"; }

fetch(){ # url  outfile
  local url="$1" out="$SRC/$2"
  if [ ! -s "$out" ]; then
    echo "downloading $2" | tee -a "$LOG"
    curl -fsSL -o "$out" "$url"
  fi
}

unpack(){ # tarball  -> echoes dir
  local tb="$SRC/$1"
  ( cd "$SRC" && /usr/bin/tar xf "$tb" )
}

# ---------------------------------------------------------------------------
log "Downloading source tarballs"
fetch "https://ftp.gnu.org/gnu/gmp/gmp-6.3.0.tar.xz"                       gmp-6.3.0.tar.xz
fetch "https://ftp.gnu.org/gnu/nettle/nettle-3.10.tar.gz"                  nettle-3.10.tar.gz
fetch "https://ftp.gnu.org/gnu/libtasn1/libtasn1-4.19.0.tar.gz"            libtasn1-4.19.0.tar.gz
fetch "https://www.gnupg.org/ftp/gcrypt/gnutls/v3.8/gnutls-3.8.8.tar.xz"   gnutls-3.8.8.tar.xz
fetch "https://download.savannah.gnu.org/releases/freetype/freetype-2.13.3.tar.xz" freetype-2.13.3.tar.xz

# ---------------------------------------------------------------------------
log "Building GMP (x86_64)"
if [ ! -f "$DEPS/lib/libgmp.dylib" ]; then
  unpack gmp-6.3.0.tar.xz
  cd "$SRC/gmp-6.3.0"
  arch -x86_64 /bin/bash -c "./configure --prefix='$DEPS' --enable-shared --disable-static --enable-cxx CC='$CC' CXX='$CXX'" >>"$LOG" 2>&1
  arch -x86_64 /bin/bash -c "make -j$JOBS" >>"$LOG" 2>&1
  arch -x86_64 /bin/bash -c "make install" >>"$LOG" 2>&1
fi

log "Building Nettle (x86_64)"
if [ ! -f "$DEPS/lib/libnettle.dylib" ]; then
  unpack nettle-3.10.tar.gz
  cd "$SRC/nettle-3.10"
  arch -x86_64 /bin/bash -c "./configure --prefix='$DEPS' --enable-shared --disable-static --disable-documentation --libdir='$DEPS/lib' CC='$CC' CFLAGS='$CFLAGS' LDFLAGS='$LDFLAGS' CPPFLAGS='$CPPFLAGS'" >>"$LOG" 2>&1
  arch -x86_64 /bin/bash -c "make -j$JOBS" >>"$LOG" 2>&1
  arch -x86_64 /bin/bash -c "make install" >>"$LOG" 2>&1
fi

log "Building libtasn1 (x86_64)"
if [ ! -f "$DEPS/lib/libtasn1.dylib" ]; then
  unpack libtasn1-4.19.0.tar.gz
  cd "$SRC/libtasn1-4.19.0"
  arch -x86_64 /bin/bash -c "./configure --prefix='$DEPS' --enable-shared --disable-static --disable-documentation CC='$CC' CFLAGS='$CFLAGS'" >>"$LOG" 2>&1
  arch -x86_64 /bin/bash -c "make -j$JOBS" >>"$LOG" 2>&1
  arch -x86_64 /bin/bash -c "make install" >>"$LOG" 2>&1
fi

log "Building GnuTLS (x86_64)"
if [ ! -f "$DEPS/lib/libgnutls.dylib" ]; then
  unpack gnutls-3.8.8.tar.xz
  cd "$SRC/gnutls-3.8.8"
  arch -x86_64 /bin/bash -c "./configure --prefix='$DEPS' --enable-shared --disable-static \
      --without-p11-kit --without-idn --with-included-unistring --with-included-libtasn1=no \
      --without-zstd --without-brotli \
      --disable-doc --disable-tests --disable-tools --disable-cxx --disable-nls --disable-guile \
      CC='$CC' CFLAGS='$CFLAGS' LDFLAGS='$LDFLAGS' CPPFLAGS='$CPPFLAGS' \
      NETTLE_CFLAGS='-I$DEPS/include' NETTLE_LIBS='-L$DEPS/lib -lnettle' \
      HOGWEED_CFLAGS='-I$DEPS/include' HOGWEED_LIBS='-L$DEPS/lib -lhogweed' \
      GMP_CFLAGS='-I$DEPS/include' GMP_LIBS='-L$DEPS/lib -lgmp' \
      LIBTASN1_CFLAGS='-I$DEPS/include' LIBTASN1_LIBS='-L$DEPS/lib -ltasn1'" >>"$LOG" 2>&1
  arch -x86_64 /bin/bash -c "make -j$JOBS" >>"$LOG" 2>&1
  arch -x86_64 /bin/bash -c "make install" >>"$LOG" 2>&1
fi

log "Building FreeType (x86_64)"
if [ ! -f "$DEPS/lib/libfreetype.dylib" ]; then
  unpack freetype-2.13.3.tar.xz
  cd "$SRC/freetype-2.13.3"
  arch -x86_64 /bin/bash -c "./configure --prefix='$DEPS' --enable-shared --disable-static \
      --without-harfbuzz --without-brotli --without-png CC='$CC' CFLAGS='$CFLAGS'" >>"$LOG" 2>&1
  arch -x86_64 /bin/bash -c "make -j$JOBS" >>"$LOG" 2>&1
  arch -x86_64 /bin/bash -c "make install" >>"$LOG" 2>&1
fi

# ---------------------------------------------------------------------------
log "Verifying built dylibs are x86_64"
for l in libgmp libnettle libhogweed libtasn1 libgnutls libfreetype; do
  f=$(ls "$DEPS"/lib/${l}*.dylib 2>/dev/null | head -1 || true)
  if [ -n "$f" ]; then printf "  %-14s %s\n" "$l" "$(lipo -archs "$f" 2>/dev/null)"; else printf "  %-14s MISSING\n" "$l"; fi
done
log "x86_64 deps build complete -> $DEPS"
