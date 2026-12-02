#!/usr/bin/env bash
# smoke-local.sh FFMPEG INPUTDIR OUTDIR [FULL_FFMPEG] : local profile. Every fixture -> FLAC on a pipe
# (stdout), then the FLAC is checked: non-empty, and when FULL_FFMPEG is given, it decodes cleanly with the full
# build and its duration is within 50 ms of the source's. Also the analysis decode (f32 WAV on a pipe) and a DSD
# resample to 88.2 kHz. Prints PASS/FAIL per case; exit 1 on any FAIL. A missing fixture is SKIP (reported).
F=$1; IN=$2; OUT=$3; FULL=${4:-}; mkdir -p "$OUT"; fail=0
B=(-nostdin -hide_banner -loglevel error -y)
dur() { "$FULL" -hide_banner -i "$1" -f null - 2>&1 | grep -o 'time=[0-9:.]*' | tail -1 | cut -d= -f2 | awk -F: '{print $1*3600+$2*60+$3}'; }
check() { # name src flac
  local n=$1 s=$2 o=$3
  if [ ! -s "$o" ]; then echo "FAIL $n (no output)"; fail=1; return; fi
  if [ -n "$FULL" ]; then
    if ! "$FULL" -v error -i "$o" -f null - 2>"$o.err" || [ -s "$o.err" ]; then echo "FAIL $n (FLAC does not decode cleanly)"; fail=1; return; fi
    local a b; a=$(dur "$s"); b=$(dur "$o")
    if awk -v a="$a" -v b="$b" 'BEGIN{d=a-b; if (d<0) d=-d; exit !(d<=0.05 && b>0)}'; then :; else echo "FAIL $n (duration src $a, flac $b)"; fail=1; return; fi
  fi
  echo "PASS $n ($(wc -c < "$o" | tr -d ' ') B)"
}
for s in s16.aiff s24.aiff s32.aiff sine.wv sine.ape alac.m4a sine.flac sine.wav sine.dsf sine.dff; do
  if [ ! -f "$IN/$s" ]; then echo "SKIP $s (fixture missing)"; continue; fi
  "$F" "${B[@]}" -i "$IN/$s" -map 0:a:0 -c:a flac -f flac - > "$OUT/$s.flac" 2>"$OUT/$s.log"
  check "flac<-$s" "$IN/$s" "$OUT/$s.flac"
  if "$F" "${B[@]}" -i "$IN/$s" -map 0:a:0 -ac 1 -c:a pcm_f32le -f wav - > "$OUT/$s.wav" 2>/dev/null && [ -s "$OUT/$s.wav" ]; then echo "PASS decode $s"; else echo "FAIL decode $s"; fail=1; fi
done
if [ -f "$IN/sine.dsf" ]; then
  "$F" "${B[@]}" -i "$IN/sine.dsf" -map 0:a:0 -ar 88200 -sample_fmt s32 -c:a flac -f flac - > "$OUT/dsf88.flac" 2>"$OUT/dsf88.log"
  check "flac 88.2k s32<-sine.dsf" "$IN/sine.dsf" "$OUT/dsf88.flac"
fi
# removed on purpose: must be refused
if "$F" "${B[@]}" -i "$IN/sine.flac" -c:a libmp3lame -f mp3 - >/dev/null 2>&1; then echo "FAIL mp3 encode still works"; fail=1; else echo "PASS no mp3 encoder"; fi
if "$F" "${B[@]}" -i "$IN/sine.flac" -c:a aac -f ipod "$OUT/x.m4a" >/dev/null 2>&1; then echo "FAIL aac encode still works"; fail=1; else echo "PASS no aac encoder"; fi
exit $fail
