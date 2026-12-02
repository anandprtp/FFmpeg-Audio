# FFmpeg Audio

A slim, audio-only build of [FFmpeg](https://ffmpeg.org) under the LGPL: the exact sources, unchanged, and the
scripts that build it for Windows, macOS and Linux.

## What it is

| | Version | Licence |
|---|---|---|
| [FFmpeg](https://ffmpeg.org) | 9.1, audio-only | LGPL 2.1 or later |
| [LAME](https://lame.sourceforge.io) (MP3) | 3.100, linked in statically | LGPL 2 |
| [libopus](https://opus-codec.org) (Opus) | 1.6.1, linked in statically | BSD 3-clause |

Built without `--enable-gpl` and without `--enable-nonfree`, so the program as a whole is LGPL 2.1 or later.
The licence texts are in [`licenses/`](licenses); [`LICENSE`](LICENSE) is FFmpeg's.

## What is here

| Path | |
|---|---|
| [`source/`](source) | The three upstream source tarballs, unchanged |
| [`build-scripts/build.sh`](build-scripts/build.sh) | Windows (x64, arm64) and Linux (x64) |
| [`build-scripts/build-macos.sh`](build-scripts/build-macos.sh) | macOS (arm64, x86_64) |
| [`BUILDINFO.md`](BUILDINFO.md) | Full configure lines, toolchains and build dates |
| [`SHA256SUMS`](SHA256SUMS) | Hashes of the built binaries |

The tarballs match upstream byte for byte:

```
1a4d394ae63d190a526cd052eb4415c156b5c5e2df37efab41a7de0b8fde2433  ffmpeg-9.1.tar.xz   https://ffmpeg.org/releases/ffmpeg-9.1.tar.xz
ddfe36cab873794038ae2c1210557ad34857a4b6bdc515785d1da9e175b1da1e  lame-3.100.tar.gz   https://downloads.sourceforge.net/project/lame/lame/3.100/lame-3.100.tar.gz
6ffcb593207be92584df15b32466ed64bbec99109f007c82205f0194572411a1  opus-1.6.1.tar.gz   https://downloads.xiph.org/releases/opus/opus-1.6.1.tar.gz
```

The only change to the sources: the build scripts delete one line (`lame_init_old`) from LAME's
`include/libmp3lame.sym`, an export of a function that does not exist.

## Building it

```sh
bash build-scripts/build.sh full          # Windows + Linux, on Ubuntu 22.04
bash build-scripts/build-macos.sh OUTDIR  # macOS, on a Mac with Xcode
```

Both scripts refuse a configure that is not LGPL 2.1 or later.
