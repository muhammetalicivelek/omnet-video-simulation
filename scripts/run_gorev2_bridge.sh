#!/usr/bin/env bash
# ==============================================================================
# Görev 2: Tek Yönlendiricili Canlı VLC Video Köprüsü Çalıştırıcısı
# Kullanım:
#   ./scripts/run_gorev2_bridge.sh          (Hızlı Cmdenv modu + gerçek VLC penceresi)
#   ./scripts/run_gorev2_bridge.sh --gui    (Görsel OMNeT++ Qtenv + gerçek VLC penceresi)
# ==============================================================================
set -eo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
OMNET_DIR="${OMNET_DIR:-$HOME/omnetpp-workspace/omnetpp-6.5.0}"
INET_DIR="${INET_DIR:-$HOME/omnetpp-workspace/inet-4.7.0}"
VIDEO_FILE="$PROJECT_DIR/media/test_stream.ts"

UI_MODE="Cmdenv"
if [[ "${1:-}" == "--gui" ]]; then
    UI_MODE="Qtenv"
fi

# 1) TAP arayüzleri hazır mı kontrol et
if ! ip link show tapa >/dev/null 2>&1 || ! ip link show tapb >/dev/null 2>&1; then
    echo "HATA: 'tapa' ve 'tapb' sanal ağ kartları bulunamadı!"
    echo "Lütfen önce bir kez şu komutu çalıştırın:"
    echo "  sudo \"$SCRIPT_DIR/setup_tap.sh\""
    exit 1
fi

# 2) Test videosu yoksa otomatik üret
if [[ ! -f "$VIDEO_FILE" ]]; then
    "$SCRIPT_DIR/generate_test_video.sh"
fi

# 3) OMNeT++ ve INET ortam değişkenlerini yükle
source "$OMNET_DIR/setenv" -q
source "$INET_DIR/setenv" -q
set -u

FFMPEG_PID=""
VLC_PID=""
cleanup() {
    echo ""
    echo "[Temizlik] Arka plandaki FFmpeg ve VLC süreçleri kapatılıyor..."
    [[ -n "$FFMPEG_PID" ]] && kill "$FFMPEG_PID" 2>/dev/null || true
    [[ -n "$VLC_PID" ]] && kill "$VLC_PID" 2>/dev/null || true
}
trap cleanup EXIT INT TERM

echo "[1/3] Gerçek VLC Media Player başlatılıyor (udp://@10.20.1.1:5004, Playout Buffer = 400 ms)..."
vlc --network-caching=400 --no-video-title-show \
    "udp://@10.20.1.1:5004" >/dev/null 2>&1 &
VLC_PID=$!

echo "[2/3] Video yayını 2 saniye ısınma (warm-up) sonrasında otomatik başlayacak..."
(
    sleep 2
    echo ">>> [t = 2s] FFmpeg gerçek zamanlı H.264 MPEG-TS yayınına başladı (10.20.1.100:5004 -> tapa -> OMNeT++ -> tapb -> VLC) <<<"
    ffmpeg -re -stream_loop -1 -hide_banner -loglevel error \
        -i "$VIDEO_FILE" \
        -c:v copy -f mpegts -mpegts_flags +resend_headers \
        "udp://10.20.1.100:5004?pkt_size=1316"
) &
FFMPEG_PID=$!

echo "[3/3] OMNeT++ SingleRouterBridge simülasyonu ($UI_MODE) başlatılıyor..."
cd "$PROJECT_DIR"
"$OMNET_DIR/bin/opp_run_release" -u "$UI_MODE" \
    --image-path="$INET_DIR/images" \
    -l "$INET_DIR/src/INET" \
    -n "$PROJECT_DIR/ned:$INET_DIR/src" \
    -f "$PROJECT_DIR/configs/gorev2_bridge.ini"
