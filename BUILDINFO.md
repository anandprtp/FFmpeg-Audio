# Slim audio-only ffmpeg: build info

Built 2026-11-28 in WSL Ubuntu-22.04 by `build/build.sh full` (the scripts, configure lines and logs are in `build/`).
License: **LGPL 2.1 or later** (configure reports this for every target; no `--enable-gpl`, no `--enable-nonfree`). libmp3lame (LGPL) and libopus (BSD-3-Clause, added 2026-11-28) are linked in statically.
The pre-Opus binaries (2026-11-28 morning) are kept in `../dist-pre-opus/`.

## Sources (sha256 computed after download)

| What | URL | sha256 |
|---|---|---|
| FFmpeg 9.1 | https://ffmpeg.org/releases/ffmpeg-9.1.tar.xz | `1a4d394ae63d190a526cd052eb4415c156b5c5e2df37efab41a7de0b8fde2433` |
| FFmpeg 9.1 signature | https://ffmpeg.org/releases/ffmpeg-9.1.tar.xz.asc | `8c0bf6017492434e11766c6cc841b30e4a6b31e896eaf813de0acd05757fd50e` |
| FFmpeg signing key | https://ffmpeg.org/ffmpeg-devel.asc | `397b3becedcd5a98769967ff1ff8501ddc89f8368b8f766e4701377d7dbaabe5` |
| LAME 3.100 | https://downloads.sourceforge.net/project/lame/lame/3.100/lame-3.100.tar.gz | `ddfe36cab873794038ae2c1210557ad34857a4b6bdc515785d1da9e175b1da1e` |
| llvm-mingw 20261117 (ucrt, ubuntu-22.04 x86_64) | https://github.com/mstorsjo/llvm-mingw/releases/download/20261117/llvm-mingw-20261117-ucrt-ubuntu-22.04-x86_64.tar.xz | `e7a15a49a2ea95e9f3d8a9d0cfabe5052a4b10fb4777cc54de5a8c27b64bb701` |
| NASM 2.16.03 | https://www.nasm.us/pub/nasm/releasebuilds/2.16.03/nasm-2.16.03.tar.xz | `1412a1c760bbd05db026b6c0d1657affd6631cd0a63cddb6f73cc6d4aa616148` |
| Opus 1.6.1 | https://downloads.xiph.org/releases/opus/opus-1.6.1.tar.gz | `6ffcb593207be92584df15b32466ed64bbec99109f007c82205f0194572411a1` (matches xiph's SHA256SUMS.txt) |

FFmpeg signature: `gpg --verify` = Good signature from "FFmpeg release signing key <ffmpeg-devel@ffmpeg.org>", primary key fingerprint `FCF9 86EA 15E6 E293 A564 4F10 B432 2F04 D676 58D8` (key fetched from ffmpeg.org, not cross-certified).

## Toolchains

- Linux: system gcc 11.4.0 (Ubuntu 11.4.0-1ubuntu1~22.04.3), glibc static.
- Windows: llvm-mingw 20261117, clang 23.1.6 (UCRT), targets x86_64-w64-mingw32 and aarch64-w64-mingw32.
- NASM 2.16.03 built from source (used by FFmpeg x86_64 asm on both x86 targets; LAME built without asm).
- LAME 3.100: `--enable-static --disable-shared --disable-frontend --disable-decoder`, CFLAGS -O2; `lame_init_old` removed from `include/libmp3lame.sym` (stale export).
- Opus 1.6.1: `--enable-static --disable-shared --disable-doc --disable-extra-programs --disable-stack-protector --disable-hardening`, CFLAGS -O2; windows-arm64 also `--disable-rtcd` (opus has no Windows-on-ARM CPU detection; NEON is always there). DNN extras (DRED, deep PLC) off, as by default. ffmpeg finds it through a small pkg-config stand-in written by `build.sh` (`pcshim`: answers only for `opus`, `-I<prefix>/include/opus`, `-L<prefix>/lib -lopus -lm`), so no system pkg-config or library can leak in.

## Configure (shared part, all targets)

```
--disable-everything --disable-autodetect --disable-network --disable-doc --disable-debug
--disable-ffplay --disable-ffprobe --disable-avdevice --disable-swscale
--enable-static --disable-shared --enable-swresample
--enable-protocol=file,pipe
--enable-demuxer=flac,mov,mp3,aac,ogg,ac3,eac3,wav
--enable-parser=flac,aac,mpegaudio,opus,vorbis,ac3
--enable-decoder=flac,alac,aac,mp3float,opus,vorbis,ac3,eac3,pcm_s16le,pcm_s24le,pcm_s32le,pcm_f32le
--enable-encoder=libmp3lame,aac,libopus,pcm_f32le
--enable-muxer=mp3,ipod,wav,ogg,opus
--enable-filter=aresample,aformat,anull,atrim
--enable-libmp3lame --enable-libopus --pkg-config=<opus prefix>/pkg-config
```
Per target (exact lines in `build/logs/configure-<target>-full.txt`):
- linux-x64: `--enable-pthreads --extra-cflags=-I<lame>/include --extra-ldflags="-L<lame>/lib -static"`
- windows-x64: `--enable-w32threads --enable-cross-compile --target-os=mingw32 --arch=x86_64 --cross-prefix=x86_64-w64-mingw32- --cc=x86_64-w64-mingw32-clang --cxx=x86_64-w64-mingw32-clang++ --ar=llvm-ar --ranlib=llvm-ranlib --nm=llvm-nm --strip=llvm-strip` + same lame flags and `-static`
- windows-arm64: as windows-x64 with `--arch=aarch64 --cross-prefix=aarch64-w64-mingw32- --cc=aarch64-w64-mingw32-clang --cxx=aarch64-w64-mingw32-clang++`

The shipped binaries are built **without** `--enable-small`. The small variant (same line + `--enable-small`) is in `build/variants/small/`.

## Binaries (stripped)

| Target | Linking | Bytes | gzip -9 bytes | sha256 |
|---|---|---|---|---|
| windows-x64/ffmpeg.exe | static (system DLLs only) | 3,970,560 | 1,934,702 (`gzip -9n`) | `d3cb5ceb8aa9b01e9720342edfe9ae815ee45f3d9a6c41e2a90418a467b17411` |
| windows-arm64/ffmpeg.exe | static (system DLLs only) | 3,312,128 | 1,784,882 | `00e1132de2553824cdfe9a3a35932dc6dca39ba6f91d0c573ef2c5a386f1d670` |
| linux-x64/ffmpeg | fully static (glibc) | 5,249,384 | 2,465,698 | `6eb97f466974a783891655222c5d77f80e81966ca1f3743d15a1ab8571a8cc16` |

External libraries per configure: libmp3lame, libopus (+ glibc's own iconv on linux-x64, as before Opus).
Opus smoke (`smoke.sh`, 2026-11-28): windows-x64 34/34 PASS, linux-x64 34/34 PASS (WSL): FLAC/ALAC/FLAC-in-MP4 -> Opus 192k
(44.1 kHz resampled to 48 kHz automatically, title + ISRC tags kept, decodes cleanly with our build and a full ffmpeg).
windows-arm64 NOT run (no arm64 machine).

Small variant for comparison: windows-x64 2,706,432 (gzip 1,306,864), windows-arm64 2,375,168 (1,228,875), linux-x64 4,016,744 (1,878,612).

Windows imports (both exes, `llvm-objdump -p`): KERNEL32.dll, SHELL32.dll, bcrypt.dll, and the UCRT api sets api-ms-win-crt-{conio,convert,environment,filesystem,heap,locale,math,private,runtime,stdio,string,time,utility}-l1-1-0.dll (part of Windows 10+).

## Speed: --enable-small vs not (windows-x64, 300 s stereo 44.1 kHz FLAC, 2 runs)

| Command | small | full |
|---|---|---|
| AAC 320k ipod | 3.99 / 4.11 s | 3.34 / 3.36 s |
| MP3 320k libmp3lame | 1.87 / 1.88 s | 1.85 / 1.84 s |
| analysis decode mono 22.05 kHz | 2.06 / 2.14 s | 2.18 / 1.78 s |

Full is ~17% faster on AAC for +0.8 MB (+0.36 MB gzip); chosen because AAC conversion is the slow path users wait on. (Measured before Opus was added.)

## macOS (arm64 + x86_64): built in CI 2026-11-30

CI run 46486459928 (job `ffmpeg-macos`, profile go, `macos-latest`): Apple clang 21.0.0 (clang-2100.1.1.101),
SDK 26.5, macOS 26.7.2; minimum macOS 11.0; ad-hoc signature; x86_64 smoke passed through Rosetta; links only
CoreFoundation, CoreMedia, CoreVideo and libSystem. Embedded per arch (`internal/ffmpeg/embedded/darwin_*.gz`):

| slice | bytes | sha256 |
|---|---|---|
| macos-arm64/ffmpeg | 3630096 | `a13906a1c9da0ae7b9482be3fdf85a97b08a93363f78f5bcd93a20e4e39848f3` |
| macos-x64/ffmpeg | 3917216 | `4e3fe9822fe1e02ba27c01a29925b823829cd37d9c3be24f63ab55acd68b8ea8` |


Since 2026-11-28 the script also builds libopus 1.6.1 per slice and writes each signed thin slice
(`OUTDIR/arm64/ffmpeg`, `OUTDIR/x86_64/ffmpeg`) beside the universal `OUTDIR/ffmpeg`.

`build/build-macos.sh OUTDIR` (added 2026-11-28) builds both slices on a macOS host with Apple clang and joins
them with `lipo` into one universal `ffmpeg` (the app is a universal .app; ffmpeg is a separate file, so the
app's per-arch 20 MB gate is unaffected). Same FFmpeg 9.1 / LAME 3.100 / NASM 2.16.03 tarballs and sha256 as
above (llvm-mingw not used). Configure = the shared part above + `--enable-pthreads --enable-cross-compile
--target-os=darwin --arch=<aarch64|x86_64> --cc="clang -arch <a> -mmacosx-version-min=11.0"` and the same LAME
include/lib flags (no `-static`: macOS links libSystem dynamically). The script refuses a configure that is not
`License: LGPL version 2.1 or later`, any dylib outside /usr/lib and /System, and a slice of the wrong arch; it
runs `smoke.sh` on the arm64 slice (and the x86_64 slice through Rosetta when present), then signs ad-hoc
(or with `SIGN_IDENTITY`, hardened runtime) and writes `BUILDINFO-macos.md` with the sha256 and toolchain.
Built in CI on macos-latest.
The signature applied here is final.

`smoke.sh` now counts bytes with `wc -c` (was GNU `stat -c%s`) so it runs on macOS too; old copy
`build/smoke.sh.pre-macos.bak`.
