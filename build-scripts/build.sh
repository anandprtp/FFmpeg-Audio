#!/usr/bin/env bash
# Slim audio-only LGPL ffmpeg. Run inside WSL Ubuntu-22.04:
#   bash build.sh [small|full]   (default: both)
# Sources are expected in ~/ffslim/dl (see BUILDINFO.md for URLs + sha256).
# PROFILE=go (default): MP3/AAC/Opus encode + analysis. PROFILE=local: playback variant (no LAME, no MP3/AAC
# encode; adds AIFF/APE/WavPack/DSF in, FLAC out). Outputs: ~/ffslim/out/<t>-<v> or ~/ffslim/out/<t>-<v>-local.
set -euo pipefail
R=~/ffslim; DL=$R/dl; TC=$R/tc; J=20
FFV=9.1; LAMEV=3.100; OPUSV=1.6.1; LLVMV=20261117; NASMV=2.16.03
LOGDIR=${LOGDIR:-$(cd "$(dirname "$0")" && pwd)/logs}
mkdir -p "$TC" "$R/src" "$LOGDIR"

cd "$DL"
sha256sum -c - <<EOF
1a4d394ae63d190a526cd052eb4415c156b5c5e2df37efab41a7de0b8fde2433  ffmpeg-$FFV.tar.xz
ddfe36cab873794038ae2c1210557ad34857a4b6bdc515785d1da9e175b1da1e  lame-$LAMEV.tar.gz
6ffcb593207be92584df15b32466ed64bbec99109f007c82205f0194572411a1  opus-$OPUSV.tar.gz
e7a15a49a2ea95e9f3d8a9d0cfabe5052a4b10fb4777cc54de5a8c27b64bb701  llvm-mingw-$LLVMV-ucrt-ubuntu-22.04-x86_64.tar.xz
1412a1c760bbd05db026b6c0d1657affd6631cd0a63cddb6f73cc6d4aa616148  nasm-$NASMV.tar.xz
EOF

# toolchains
[ -d "$TC/llvm-mingw" ] || { tar xf "$DL/llvm-mingw-$LLVMV-ucrt-ubuntu-22.04-x86_64.tar.xz" -C "$TC"; mv "$TC/llvm-mingw-$LLVMV-ucrt-ubuntu-22.04-x86_64" "$TC/llvm-mingw"; }
if [ ! -x "$TC/nasm/bin/nasm" ]; then
  rm -rf "$R/src/nasm-$NASMV"; tar xf "$DL/nasm-$NASMV.tar.xz" -C "$R/src"
  (cd "$R/src/nasm-$NASMV" && ./configure --prefix="$TC/nasm" && make -j$J && make install) > "$LOGDIR/nasm.log" 2>&1
fi
export PATH="$TC/nasm/bin:$TC/llvm-mingw/bin:$PATH"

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
PROFILE=${PROFILE:-go}; SFX=""
if [ "$PROFILE" = local ]; then
  SFX=-local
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

# ffmpeg finds libopus only through pkg-config; this stand-in answers for opus alone, from the
# static build in prefix $1 (no system pkg-config or system library can leak in).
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

build_target() { # name variant
  local t=$1 v=$2 host cc cross=() thr ldx
  case $t in
    linux-x64)     host="";                     thr=--enable-pthreads;  ldx="-static" ;;
    windows-x64)   host=x86_64-w64-mingw32;     thr=--enable-w32threads; ldx="-static" ;;
    windows-arm64) host=aarch64-w64-mingw32;    thr=--enable-w32threads; ldx="-static" ;;
  esac
  local B=$R/b/$t-$v$SFX P=$R/b/$t-lame; rm -rf "$B"; mkdir -p "$B"
  # LAME (static lib only) once per target; the local profile does not use it
  if [ "$PROFILE" = go ] && [ ! -f "$P/lib/libmp3lame.a" ]; then
    rm -rf "$R/src/lame-$t"; mkdir -p "$R/src/lame-$t"; tar xf "$DL/lame-$LAMEV.tar.gz" -C "$R/src/lame-$t" --strip-components=1
    # 3.100 exports lame_init_old, which does not exist: harmless for static, drop it anyway
    sed -i '/lame_init_old/d' "$R/src/lame-$t/include/libmp3lame.sym"
    ( cd "$R/src/lame-$t"
      if [ -n "$host" ]; then ./configure --host=$host CC=$host-clang --prefix="$P" --enable-static --disable-shared --disable-frontend --disable-decoder --disable-gtktest --enable-nasm=no CFLAGS="-O2"
      else ./configure --prefix="$P" --enable-static --disable-shared --disable-frontend --disable-decoder --disable-gtktest CFLAGS="-O2"; fi
      make -j$J && make install ) > "$LOGDIR/lame-$t.log" 2>&1
  fi
  # libopus (BSD, static lib only) once per target, go profile only
  local O=$R/b/$t-opus
  if [ "$PROFILE" = go ] && [ ! -f "$O/lib/libopus.a" ]; then
    rm -rf "$R/src/opus-$t"; mkdir -p "$R/src/opus-$t"; tar xf "$DL/opus-$OPUSV.tar.gz" -C "$R/src/opus-$t" --strip-components=1
    local oh=(); [ -n "$host" ] && oh=(--host=$host CC=$host-clang)
    # aarch64 always has NEON; opus has no Windows-on-ARM CPU detection for the optional extras
    [ "$t" = windows-arm64 ] && oh+=(--disable-rtcd)
    ( cd "$R/src/opus-$t"
      ./configure "${oh[@]}" --prefix="$O" --enable-static --disable-shared --disable-doc --disable-extra-programs \
        --disable-stack-protector --disable-hardening CFLAGS="-O2"
      make -j$J && make install ) > "$LOGDIR/opus-$t.log" 2>&1
  fi
  [ "$PROFILE" = go ] && pcshim "$O"
  [ -n "$host" ] && cross=(--enable-cross-compile --target-os=mingw32 --arch=${host%%-*} --cross-prefix=$host- --cc=$host-clang --cxx=$host-clang++ --ar=llvm-ar --ranlib=llvm-ranlib --nm=llvm-nm --strip=llvm-strip)
  local small=(); [ "$v" = small ] && small=(--enable-small)
  tar xf "$DL/ffmpeg-$FFV.tar.xz" -C "$B" --strip-components=1
  cd "$B"
  local lame=(--extra-cflags="-I$P/include" --extra-ldflags="-L$P/lib $ldx")
  local pc=(--pkg-config="$O/pkg-config")
  [ "$PROFILE" = local ] && { lame=(--extra-ldflags="$ldx"); pc=(--pkg-config=false); }
  local cfg=(./configure "${COMMON[@]}" "${small[@]}" $thr "${cross[@]}" "${pc[@]}" "${lame[@]}")
  local n=$t-$v$SFX
  printf '%q ' "${cfg[@]}" > "$LOGDIR/configure-$n.txt"; echo >> "$LOGDIR/configure-$n.txt"
  "${cfg[@]}" > "$LOGDIR/ffmpeg-$n.configure.log" 2>&1 || { tail -30 ffbuild/config.log; return 1; }
  grep -q '^License: LGPL version 2.1 or later' "$LOGDIR/ffmpeg-$n.configure.log" || { echo "not LGPL 2.1+"; return 1; }
  make -j$J > "$LOGDIR/ffmpeg-$n.make.log" 2>&1
  local exe=ffmpeg; [ -n "$host" ] && exe=ffmpeg.exe
  mkdir -p "$R/out/$n"; cp "$exe" "$R/out/$n/"
  if [ -n "$host" ]; then llvm-strip "$R/out/$n/$exe"; else strip "$R/out/$n/$exe"; fi
  ls -l "$R/out/$n/$exe"
}

for v in ${1:-small full}; do for t in linux-x64 windows-x64 windows-arm64; do
  echo "== $t $v"; build_target $t $v
done; done
