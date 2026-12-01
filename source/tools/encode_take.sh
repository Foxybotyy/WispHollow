#!/usr/bin/env bash
# Encode a recorded tour take (Godot Movie Maker MJPEG AVI) to the final MP4.
# usage: encode_take.sh <take.avi> <tour_start_frame> <out.mp4> [seconds=90]
# - cuts the take to start at the tour (after the settle frames), 2560x1440 @ 60 fps
# - JPEG full-range BT.601 -> video-range BT.709, H.264 High, short fade in/out
# - game audio only, loudness-levelled in two passes (linear gain, true-peak safe)
set -euo pipefail
BIN="/c/Users/badfo/AppData/Local/Microsoft/WinGet/Packages/Gyan.FFmpeg_Microsoft.Winget.Source_8wekyb3d8bbwe/ffmpeg-9.0.2-full_build/bin"
FF="$BIN/ffmpeg.exe"
IN="$1"; START_FRAME="$2"; OUT="$3"; DUR="${4:-90}"
SS=$(awk "BEGIN { printf \"%.4f\", $START_FRAME / 60 }")
VFO=$(awk "BEGIN { printf \"%.3f\", $DUR - 1.0 }")
AFO=$(awk "BEGIN { printf \"%.3f\", $DUR - 1.4 }")
AFADE="afade=t=in:st=0:d=0.4,afade=t=out:st=$AFO:d=1.4"

# pass 1: measure loudness of the faded cut
STATS=$("$FF" -hide_banner -nostats -ss "$SS" -i "$IN" -t "$DUR" -vn \
  -af "$AFADE,loudnorm=I=-18:TP=-1.5:LRA=14:print_format=json" -f null - 2>&1 | sed -n '/^{/,/^}/p')
get() { echo "$STATS" | grep "\"$1\"" | sed 's/.*: "\(.*\)".*/\1/'; }
MI=$(get input_i); MTP=$(get input_tp); MLRA=$(get input_lra); MTH=$(get input_thresh); OFF=$(get target_offset)
echo "measured: I=$MI LUFS  TP=$MTP dBTP  LRA=$MLRA  thresh=$MTH  offset=$OFF"

# pass 2: encode
"$FF" -hide_banner -y -ss "$SS" -i "$IN" -t "$DUR" \
  -vf "scale=in_range=full:out_range=tv:in_color_matrix=bt601:out_color_matrix=bt709:flags=lanczos+accurate_rnd+full_chroma_int,format=yuv420p,fade=t=in:st=0:d=0.4,fade=t=out:st=$VFO:d=1.0" \
  -af "$AFADE,loudnorm=I=-18:TP=-1.5:LRA=14:measured_I=$MI:measured_TP=$MTP:measured_LRA=$MLRA:measured_thresh=$MTH:offset=$OFF:linear=true,aresample=48000" \
  -c:v libx264 -preset slow -crf 23 -maxrate 80M -bufsize 160M -profile:v high -level:v 5.1 -g 120 -bf 3 \
  -colorspace bt709 -color_primaries bt709 -color_trc bt709 -color_range tv \
  -c:a aac -b:a 256k -ar 48000 -movflags +faststart \
  -metadata title="Wisp Hollow - gameplay" "$OUT"
