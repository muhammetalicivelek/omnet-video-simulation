#!/usr/bin/env bash
# ==============================================================================
# Zaman Damgalı (Timecode) H.264 MPEG-TS Test Videosu Üretim Betiği
# Üzerinde canlı saniye ve kare (frame) sayacı bulunan 65 saniyelik 480p@30fps
# H.264 MPEG-TS video üretir.
# - keyint=30 (her 1 saniyede bir IDR Keyframe) ve repeat-headers=1 + resend_headers
#   sayesinde t=20s arızasından sonra rota yakınsadığı anda VLC görüntüyü anında kurtarır!
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
MEDIA_DIR="$PROJECT_DIR/media"
OUTPUT_FILE="$MEDIA_DIR/test_stream.ts"

mkdir -p "$MEDIA_DIR"
rm -f "$MEDIA_DIR/test_stream.mp4"

echo "65 saniyelik H.264 MPEG-TS test videosu üretiliyor: $OUTPUT_FILE ..."
ffmpeg -y -hide_banner -loglevel warning \
    -f lavfi -i "testsrc2=size=854x480:rate=30:duration=65" \
    -vf "drawbox=x=20:y=20:w=560:h=80:color=black@0.75:t=fill,drawtext=text='BIL4045 Hybrid Video | Time\: %{pts\:hms} | Frame\: %{n}':x=35:y=48:fontsize=22:fontcolor=yellow" \
    -c:v libx264 -preset veryfast -profile:v main -pix_fmt yuv420p \
    -b:v 800k -maxrate 900k -bufsize 1800k \
    -x264-params "keyint=30:min-keyint=30:scenecut=0:repeat-headers=1" \
    -f mpegts -mpegts_flags +resend_headers \
    "$OUTPUT_FILE"

ls -lh "$OUTPUT_FILE"
echo "Test videosu hazır!"
