#!/usr/bin/env bash
# smoke.sh FFMPEG INPUTDIR OUTDIR : runs the app's exact command shapes, prints PASS/FAIL per case.
# For a Windows exe run from Git Bash (paths passed as-is) or from WSL with Windows-style paths.
F=$1; IN=$2; OUT=$3; mkdir -p "$OUT"; fail=0
run() { local name=$1 out=$2; shift 2
  if "$@" && [ -s "$out" ]; then echo "PASS $name ($(wc -c < "$out" | tr -d " ") B)"; else echo "FAIL $name rc=$?"; fail=1; fi; }
B=(-nostdin -hide_banner -loglevel error -y)
for s in sine.flac sine_alac.m4a sine_flac_frag.mp4; do
  run "aac<-$s" "$OUT/$s.aac.part" "$F" "${B[@]}" -i "$IN/$s" -map 0:a:0 -map_metadata -1 -c:a aac -b:a 320k -f ipod -movflags +faststart "$OUT/$s.aac.part"
  run "mp3<-$s" "$OUT/$s.mp3.part" "$F" "${B[@]}" -i "$IN/$s" -map 0:a:0 -map_metadata -1 -c:a libmp3lame -b:a 320k -id3v2_version 4 -write_id3v1 0 -metadata title=Sine -metadata artist=Test -metadata TSRC=XX0000000001 -f mp3 "$OUT/$s.mp3.part"
  # Opus is 48 kHz only: the 44.1 kHz sources prove the automatic resample works
  run "opus<-$s" "$OUT/$s.opus.part" "$F" "${B[@]}" -i "$IN/$s" -map 0:a:0 -map_metadata -1 -c:a libopus -b:a 192k -metadata title=Sine -metadata ISRC=XX0000000001 -f opus "$OUT/$s.opus.part"
  run "decode own opus<-$s" "$OUT/$s.opus.wav" "$F" "${B[@]}" -i "$OUT/$s.opus.part" -c:a pcm_f32le -f wav "$OUT/$s.opus.wav"
done
for s in sine.flac sine.mp3 sine_aac.m4a sine.opus sine.ogg sine_ac3.mp4 sine_eac3.mp4 sine_alac.m4a sine_flac_frag.mp4 noext_aac noext_flac; do
  rm -f "$OUT/$s.wav"
  if "$F" "${B[@]}" -i "$IN/$s" -map 0:a:0 -map_metadata -1 -ac 1 -c:a pcm_f32le -f wav - > "$OUT/$s.wav" && [ -s "$OUT/$s.wav" ]; then echo "PASS decode $s ($(wc -c < "$OUT/$s.wav" | tr -d " ") B)"; else echo "FAIL decode $s"; fail=1; fi
  if "$F" "${B[@]}" -ss 3 -i "$IN/$s" -t 2 -map 0:a:0 -map_metadata -1 -ac 1 -ar 22050 -c:a pcm_f32le -f wav - > "$OUT/$s.seek.wav" && [ -s "$OUT/$s.seek.wav" ]; then echo "PASS decode -ss3 -t2 -ar22050 $s ($(wc -c < "$OUT/$s.seek.wav" | tr -d " ") B)"; else echo "FAIL seek $s"; fail=1; fi
done
exit $fail
