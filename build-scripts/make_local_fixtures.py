"""Fixtures for the local profile smoke test: python -I make_local_fixtures.py FULL_FFMPEG OUTDIR
Made with a full ffmpeg: AIFF 16/24/32-bit (pcm_s16be/s24be/s32be), WavPack, ALAC .m4a, FLAC, WAV.
Written here (ffmpeg has no DSF or DSDIFF muxer): sine.dsf (LSB first) and sine.dff (MSB first, uncompressed), DSD64 stereo, 1 s, first-order sigma-delta of a 1 kHz sine.
APE (no encoder anywhere on this PC) is not made here: put a .ape into OUTDIR by hand (smoke-local.sh skips if absent).
"""
import math
import os
import struct
import subprocess
import sys

full, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)
src = ["-f", "lavfi", "-i", "sine=frequency=1000:sample_rate=44100:duration=3", "-ac", "2"]


def ff(*args):
    subprocess.run([full, "-nostdin", "-hide_banner", "-loglevel", "error", "-y", *args], check=True)


ff(*src, "-c:a", "pcm_s16be", os.path.join(out, "s16.aiff"))
ff(*src, "-c:a", "pcm_s24be", os.path.join(out, "s24.aiff"))
ff(*src, "-c:a", "pcm_s32be", os.path.join(out, "s32.aiff"))
ff(*src, "-c:a", "wavpack", os.path.join(out, "sine.wv"))
ff(*src, "-c:a", "alac", os.path.join(out, "alac.m4a"))
ff(*src, "-c:a", "flac", os.path.join(out, "sine.flac"))
ff(*src, "-c:a", "pcm_s16le", os.path.join(out, "sine.wav"))


def dsf(path, seconds=1, rate=2822400, ch=2, block=4096):
    n = rate * seconds
    chans = []
    for c in range(ch):
        bits = bytearray((n + 7) // 8)
        acc, y = 0.0, 0.0
        w = 2 * math.pi * 1000 / rate
        for i in range(n):
            x = 0.5 * math.sin(w * i + c)
            acc += x - y
            b = 1 if acc >= 0 else 0
            y = 1.0 if b else -1.0
            if b:
                bits[i >> 3] |= 1 << (i & 7)  # DSF: LSB first
        pad = (-len(bits)) % block
        chans.append(bytes(bits) + b"\x00" * pad)
    blocks = len(chans[0]) // block
    data = b"".join(chans[c][k * block:(k + 1) * block] for k in range(blocks) for c in range(ch))
    fmt = b"fmt " + struct.pack("<QIIIIIIQII", 52, 1, 0, 2, ch, rate, 1, n, block, 0)
    body = fmt + b"data" + struct.pack("<Q", 12 + len(data)) + data
    total = 28 + len(body)
    with open(path, "wb") as f:
        f.write(b"DSD " + struct.pack("<QQQ", 28, total, 0) + body)


def dsd_bits(n, rate, c):
    """first-order sigma-delta of a 1 kHz sine, MSB-first bytes (DSDIFF bit order)"""
    bits = bytearray((n + 7) // 8)
    acc, y, w = 0.0, 0.0, 2 * math.pi * 1000 / rate
    for i in range(n):
        acc += 0.5 * math.sin(w * i + c) - y
        b = acc >= 0
        y = 1.0 if b else -1.0
        if b:
            bits[i >> 3] |= 0x80 >> (i & 7)
    return bits


def chunk(cid, body):
    return cid + struct.pack(">Q", len(body)) + body + (b"\x00" if len(body) % 2 else b"")


def dff(path, seconds=1, rate=2822400, ch=2):
    n = rate * seconds
    chans = [dsd_bits(n, rate, c) for c in range(ch)]
    data = bytes(b for frame in zip(*chans) for b in frame)  # byte-interleaved
    name = b"not compressed"
    prop = b"SND " + chunk(b"FS  ", struct.pack(">I", rate)) \
        + chunk(b"CHNL", struct.pack(">H", ch) + b"SLFT" + b"SRGT") \
        + chunk(b"CMPR", b"DSD " + bytes([len(name)]) + name + (b"\x00" if (len(name) + 1) % 2 else b""))
    form = b"DSD " + chunk(b"FVER", struct.pack(">I", 0x01050000)) + chunk(b"PROP", prop) + chunk(b"DSD ", data)
    with open(path, "wb") as f:
        f.write(chunk(b"FRM8", form))


dsf(os.path.join(out, "sine.dsf"))
dff(os.path.join(out, "sine.dff"))
print("fixtures in", out, sorted(os.listdir(out)))
