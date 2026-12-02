#!/usr/bin/env bash
# Slim audio-only LGPL ffmpeg, macOS: an arm64 and an x86_64 slice, each signed on its own, plus the two joined
# into one universal file.
# Same sources, pins and configure line as build.sh; Apple clang from the Xcode command line tools.
# Runs on a macOS runner (GitHub macos-14 = arm64); needs curl, shasum, make, lipo, codesign.
#   bash build-macos.sh OUTDIR  -> OUTDIR/{arm64,x86_64}/ffmpeg (thin), OUTDIR/ffmpeg (universal), logs, BUILDINFO-macos.md
# SIGN_IDENTITY (optional): a Developer ID to sign with (hardened runtime) instead of ad-hoc. The app pins the
# sha256 of the exact shipped bytes, so whatever signs here is final: app packaging must never re-sign it.
# PROFILE=local builds the local variant (same switch as build.sh; smoke-local.sh instead of smoke.sh).
set -euo pipefail
OUT=${1:?usage: build-macos.sh OUTDIR}
mkdir -p "$OUT"; OUT=$(cd "$OUT" && pwd)
HERE=$(cd "$(dirname "$0")" && pwd)
W=${WORK:-$(mktemp -d)}; DL=$W/dl; LOG=$OUT/logs; J=$(sysctl -n hw.ncpu)
FFV=9.1; LAMEV=3.100; OPUSV=1.6.1; NASMV=2.16.03; MIN=11.0
mkdir -p "$DL" "$LOG" "$W/src" "$W/tc" "$W/b"

fetch() { [ -f "$DL/$2" ] || curl -fsSL --retry 3 -o "$DL/$2" "$1"; }
fetch "https://ffmpeg.org/releases/ffmpeg-$FFV.tar.xz" "ffmpeg-$FFV.tar.xz"
fetch "https://downloads.sourceforge.net/project/lame/lame/$LAMEV/lame-$LAMEV.tar.gz" "lame-$LAMEV.tar.gz"
fetch "https://www.nasm.us/pub/nasm/releasebuilds/$NASMV/nasm-$NASMV.tar.xz" "nasm-$NASMV.tar.xz"
fetch "https://downloads.xiph.org/releases/opus/opus-$OPUSV.tar.gz" "opus-$OPUSV.tar.gz"
(cd "$DL" && shasum -a 256 -c - <<EOF
1a4d394ae63d190a526cd052eb4415c156b5c5e2df37efab41a7de0b8fde2433  ffmpeg-$FFV.tar.xz
ddfe36cab873794038ae2c1210557ad34857a4b6bdc515785d1da9e175b1da1e  lame-$LAMEV.tar.gz
1412a1c760bbd05db026b6c0d1657affd6631cd0a63cddb6f73cc6d4aa616148  nasm-$NASMV.tar.xz
6ffcb593207be92584df15b32466ed64bbec99109f007c82205f0194572411a1  opus-$OPUSV.tar.gz
EOF
)

# NASM for the x86_64 slice's asm (runs on the build host)
if [ ! -x "$W/tc/nasm/bin/nasm" ]; then
  rm -rf "$W/src/nasm-$NASMV"; tar xf "$DL/nasm-$NASMV.tar.xz" -C "$W/src"
  (cd "$W/src/nasm-$NASMV" && ./configure --prefix="$W/tc/nasm" && make -j"$J" && make install) > "$LOG/nasm.log" 2>&1
fi
export PATH="$W/tc/nasm/bin:$PATH"

# keep in step with build.sh COMMON
COMMON=(--disable-everything --disable-autodetect --disable-network --disable-doc --disable-debug
  --disable-ffplay --disable-ffprobe --disable-avdevice --disable-swscale
  --enable-static --disable-shared --enable-swresample
  --enable-protocol=file,pipe
  --enable-demuxer=flac,mov,mp3,aac,ogg,ac3,eac3,wav
  --enable-parser=flac,aac,mpegaudio,opus,vorbis,ac3
  --enable-decoder=flac,alac,aac,mp3float,opus,vorbis,ac3,eac3,pcm_s16le,pcm_s24le,pcm_s32le,pcm_f32le
  --enable-encoder=libmp3lame,aac,libopus,pcm_f32le
  --enable-muxer=mp3,ipod,wav,ogg,opus
  --enable-filter=aresample,aformat,anull,atrim
  --enable-libmp3lame --enable-libopus)
PROFILE=${PROFILE:-go}
if [ "$PROFILE" = local ]; then # keep in step with build.sh
  COMMON=(--disable-everything --disable-autodetect --disable-network --disable-doc --disable-debug
    --disable-ffplay --disable-ffprobe --disable-avdevice --disable-swscale
    --enable-static --disable-shared --enable-swresample
    --enable-protocol=file,pipe
    --enable-demuxer=flac,mov,mp3,aac,ogg,ac3,eac3,wav,aiff,ape,wv,dsf,iff
    --enable-parser=flac,aac,mpegaudio,opus,vorbis,ac3
    --enable-decoder=flac,alac,aac,mp3float,opus,vorbis,ac3,eac3,pcm_s16le,pcm_s24le,pcm_s32le,pcm_f32le,ape,wavpack,dsd_lsbf,dsd_msbf,dsd_lsbf_planar,dsd_msbf_planar,pcm_s16be,pcm_s24be,pcm_s32be
    --enable-encoder=flac,pcm_f32le
    --enable-muxer=flac,wav
    --enable-filter=aresample,aformat,anull,atrim)
elif [ "$PROFILE" != go ]; then echo "PROFILE must be go or local"; exit 1; fi

# ffmpeg finds libopus only through pkg-config; this stand-in answers for opus alone (as build.sh).
pcshim() {
  cat > "$1/pkg-config" <<SHIM
#!/bin/sh
for a; do case \$a in
  --version) echo 0.29.2; exit 0 ;; --modversion) echo $OPUSV; exit 0 ;;
  --cflags) c=1 ;; --libs) l=1 ;; --exists|--print-errors|--static|opus) ;; *) exit 1 ;;
esac; done
[ -n "\$c" ] && echo "-I$1/include/opus"
[ -n "\$l" ] && echo "-L$1/lib -lopus -lm"
exit 0
SHIM
  chmod +x "$1/pkg-config"
}

build_arch() { # arm64 | x86_64
  local a=$1 host fa
  case $a in arm64) host=aarch64-apple-darwin; fa=aarch64 ;; x86_64) host=x86_64-apple-darwin; fa=x86_64 ;; esac
  local cc="clang -arch $a -mmacosx-version-min=$MIN" cxx="clang++ -arch $a -mmacosx-version-min=$MIN"
  local P=$W/b/lame-$a B=$W/b/ffmpeg-$a
  if [ "$PROFILE" = go ] && [ ! -f "$P/lib/libmp3lame.a" ]; then
    rm -rf "$W/src/lame-$a"; mkdir -p "$W/src/lame-$a"; tar xf "$DL/lame-$LAMEV.tar.gz" -C "$W/src/lame-$a" --strip-components=1
    sed -i.bak '/lame_init_old/d' "$W/src/lame-$a/include/libmp3lame.sym" # stale export, as build.sh
    ( cd "$W/src/lame-$a"
      ./configure --host="$host" CC="$cc" --prefix="$P" --enable-static --disable-shared --disable-frontend \
        --disable-decoder --disable-gtktest --enable-nasm=no CFLAGS="-O2"
      make -j"$J" && make install ) > "$LOG/lame-macos-$a.log" 2>&1
  fi
  local O=$W/b/opus-$a
  if [ "$PROFILE" = go ] && [ ! -f "$O/lib/libopus.a" ]; then
    rm -rf "$W/src/opus-$a"; mkdir -p "$W/src/opus-$a"; tar xf "$DL/opus-$OPUSV.tar.gz" -C "$W/src/opus-$a" --strip-components=1
    ( cd "$W/src/opus-$a"
      ./configure --host="$host" CC="$cc" --prefix="$O" --enable-static --disable-shared --disable-doc \
        --disable-extra-programs CFLAGS="-O2"
      make -j"$J" && make install ) > "$LOG/opus-macos-$a.log" 2>&1
  fi
  [ "$PROFILE" = go ] && pcshim "$O"
  rm -rf "$B"; mkdir -p "$B"; tar xf "$DL/ffmpeg-$FFV.tar.xz" -C "$B" --strip-components=1
  local link=(--extra-cflags="-I$P/include" --extra-ldflags="-L$P/lib -arch $a -mmacosx-version-min=$MIN")
  local pc=(--pkg-config="$O/pkg-config")
  [ "$PROFILE" = local ] && { link=(--extra-ldflags="-arch $a -mmacosx-version-min=$MIN"); pc=(--pkg-config=false); }
  local cfg=(./configure "${COMMON[@]}" --enable-pthreads
    --enable-cross-compile --target-os=darwin --arch="$fa" --cc="$cc" --cxx="$cxx" "${pc[@]}" "${link[@]}")
  ( cd "$B"
    printf '%q ' "${cfg[@]}" > "$LOG/configure-macos-$a-full.txt"; echo >> "$LOG/configure-macos-$a-full.txt"
    "${cfg[@]}" > "$LOG/ffmpeg-macos-$a-full.configure.log" 2>&1 || { tail -30 ffbuild/config.log; exit 1; }
    # LGPL only: refuse a build that configure would license otherwise
    grep -q '^License: LGPL version 2.1 or later' "$LOG/ffmpeg-macos-$a-full.configure.log" || { echo "not LGPL 2.1+"; exit 1; }
    make -j"$J" > "$LOG/ffmpeg-macos-$a-full.make.log" 2>&1
    strip ffmpeg
    [ "$(lipo -archs ffmpeg)" = "$a" ] || { echo "slice is $(lipo -archs ffmpeg), want $a"; exit 1; } )
}

build_arch arm64
build_arch x86_64
# strip broke the linker's ad-hoc signature; arm64 runs nothing unsigned. Each slice is signed on its own (the
# app embeds and pins a thin slice), then joined; lipo keeps each slice's signature.
for a in arm64 x86_64; do
  mkdir -p "$OUT/$a"; cp "$W/b/ffmpeg-$a/ffmpeg" "$OUT/$a/ffmpeg"
  if [ -n "${SIGN_IDENTITY:-}" ]; then
    codesign --force --options runtime --timestamp -s "$SIGN_IDENTITY" "$OUT/$a/ffmpeg"
  else
    codesign --force -s - "$OUT/$a/ffmpeg"
  fi
  codesign --verify --strict "$OUT/$a/ffmpeg"
done
lipo -create "$OUT/arm64/ffmpeg" "$OUT/x86_64/ffmpeg" -output "$OUT/ffmpeg"
codesign --verify --strict "$OUT/ffmpeg"

# linked only against the system (no Homebrew/MacPorts dylib may leak in)
otool -L "$OUT/ffmpeg" | awk '/^[[:space:]]/{print $1}' | sort -u > "$LOG/otool-L.txt"
if grep -v -E '^/usr/lib/|^/System/Library/' "$LOG/otool-L.txt"; then echo "non-system dylib linked"; exit 1; fi

# the app's exact jobs, native slice; the x86_64 slice through Rosetta when the runner has it
smoke() { if [ "$PROFILE" = local ]; then bash "$HERE/smoke-local.sh" "$1" "$HERE/smoke-local" "$2"; else bash "$HERE/smoke.sh" "$1" "$HERE/smoke" "$2"; fi; }
smoke "$OUT/ffmpeg" "$W/smoke-arm64"
if arch -x86_64 /usr/bin/true 2>/dev/null; then
  printf '#!/bin/sh\nexec arch -x86_64 "%s" "$@"\n' "$OUT/ffmpeg" > "$W/ffmpeg-x86_64"; chmod +x "$W/ffmpeg-x86_64"
  smoke "$W/ffmpeg-x86_64" "$W/smoke-x86_64"
  x86="smoke passed through Rosetta"
else
  x86="NOT smoke-tested (no Rosetta on this runner)"
fi

sha=$(shasum -a 256 "$OUT/ffmpeg" | awk '{print $1}')
{
  echo "# macOS universal ffmpeg, profile $PROFILE ($(date -u +%Y-%m-%d))"
  echo
  echo "- universal sha256: \`$sha\`  bytes: $(wc -c < "$OUT/ffmpeg" | tr -d ' ')"
  for a in arm64 x86_64; do
    echo "- $a/ffmpeg sha256: \`$(shasum -a 256 "$OUT/$a/ffmpeg" | awk '{print $1}')\`  bytes: $(wc -c < "$OUT/$a/ffmpeg" | tr -d ' ')  gzip -9n: $(gzip -9nc "$OUT/$a/ffmpeg" | wc -c | tr -d ' ')"
  done
  echo "- slices: $(lipo -archs "$OUT/ffmpeg"); minimum macOS $MIN; x86_64 $x86"
  echo "- signature: $(if [ -n "${SIGN_IDENTITY:-}" ]; then echo "Developer ID (hardened runtime)"; else echo "ad-hoc"; fi)"
  echo "- toolchain: $(clang --version | head -1); $(xcrun --show-sdk-version 2>/dev/null | sed 's/^/SDK /'); macOS $(sw_vers -productVersion)"
  echo "- NASM $NASMV built from source; $([ "$PROFILE" = go ] && echo "LAME $LAMEV, Opus $OPUSV and ")FFmpeg $FFV from the tarballs in BUILDINFO.md (sha256 checked)"
  echo "- linked: $(tr '\n' ' ' < "$LOG/otool-L.txt")"
  echo "- configure lines: logs/configure-macos-{arm64,x86_64}-full.txt"
} > "$OUT/BUILDINFO-macos.md"
cat "$OUT/BUILDINFO-macos.md"
