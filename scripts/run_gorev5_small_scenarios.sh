#!/usr/bin/env bash
# ==============================================================================
# Görev 5: Küçük Topoloji (8 Yönlendirici) — 5 Zorunlu Senaryo Çalıştırıcısı
#
# Kullanım Örnekleri:
#   ./scripts/run_gorev5_small_scenarios.sh S1_LowTimers
#   ./scripts/run_gorev5_small_scenarios.sh S1_DefaultTimers
#   ./scripts/run_gorev5_small_scenarios.sh S1_HighTimers
#   ./scripts/run_gorev5_small_scenarios.sh S2_OSPF_LinkFailure
#   ./scripts/run_gorev5_small_scenarios.sh S3_eBGP_LinkFailure
#   ./scripts/run_gorev5_small_scenarios.sh S4_OSPF_NodeFailure
#   ./scripts/run_gorev5_small_scenarios.sh S5_eBGP_NodeFailure
#
# Görsel OMNeT++ Qtenv penceresiyle açmak için sonuna --gui ekleyin:
#   ./scripts/run_gorev5_small_scenarios.sh S4_OSPF_NodeFailure --gui
#   (Not: Qtenv açılınca üst bardaki üçlü yeşil ok 'Express / F7' tuşuna basın!)
# ==============================================================================
set -eo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
OMNET_DIR="${OMNET_DIR:-$HOME/omnetpp-workspace/omnetpp-6.5.0}"
INET_DIR="${INET_DIR:-$HOME/omnetpp-workspace/inet-4.7.0}"
VIDEO_FILE="$PROJECT_DIR/media/test_stream.ts"
INI_FILE="$PROJECT_DIR/configs/gorev5_small_scenarios.ini"

SCENARIO="${1:-}"
MODE_FLAG="${2:-}"

print_usage() {
    cat <<EOF
Kullanım:
  $0 <SENARYO_ADI> [--gui | --no-vlc]

Mevcut Senaryolar (Küçük Topoloji - 8 Yönlendirici, 0-60 sn):
  1) Normal Operasyon (Zamanlayıcı Duyarlılık Analizi - Arıza Yok):
     - S1_LowTimers          : OSPF Hello=1s/Dead=4s,   eBGP KeepAlive=1s/Hold=3s
     - S1_DefaultTimers      : OSPF Hello=5s/Dead=20s,  eBGP KeepAlive=10s/Hold=30s
     - S1_HighTimers         : OSPF Hello=20s/Dead=80s, eBGP KeepAlive=60s/Hold=180s

  2) t = 20 sn Arıza ve Yedek Yola Geçiş (Failover) Senaryoları:
     - S2_OSPF_LinkFailure   : t=20s R1 <--> R2 aktif OSPF kablosu kopar
     - S3_eBGP_LinkFailure   : t=20s R3 <--> R5 birincil eBGP kablosu kopar
     - S4_OSPF_NodeFailure   : t=20s R2 saf OSPF iç omurga yönlendiricisi çöker
     - S5_eBGP_NodeFailure   : t=20s R3 birincil eBGP sınır yönlendiricisi (ASBR) çöker

Örnek:
  $0 S4_OSPF_NodeFailure
  $0 S4_OSPF_NodeFailure --gui
EOF
}

if [[ -z "$SCENARIO" || "$SCENARIO" == "--help" || "$SCENARIO" == "-h" || "$SCENARIO" == "--list" ]]; then
    print_usage
    exit 0
fi

case "$SCENARIO" in
    S1_LowTimers|S1_DefaultTimers|S1_HighTimers|S2_OSPF_LinkFailure|S3_eBGP_LinkFailure|S4_OSPF_NodeFailure|S5_eBGP_NodeFailure)
        ;;
    *)
        echo "HATA: Bilinmeyen senaryo adı: '$SCENARIO'"
        echo ""
        print_usage
        exit 1
        ;;
esac

UI_MODE="Cmdenv"
LAUNCH_VLC=1
if [[ "$MODE_FLAG" == "--gui" ]]; then
    UI_MODE="Qtenv"
elif [[ "$MODE_FLAG" == "--no-vlc" ]]; then
    LAUNCH_VLC=0
fi

if pgrep -f "opp_run_release" >/dev/null 2>&1 || pgrep -f "udp://10.20.1.100:5004" >/dev/null 2>&1; then
    echo "HATA: Arka planda hala acik kalan bir OMNeT++ (Qtenv/Cmdenv) veya FFmpeg yayini var!"
    echo "Iki yayinin ust uste binmemesi icin once acik Qtenv/VLC penceresini kapatin."
    exit 1
fi

if ! ip link show tapa >/dev/null 2>&1 || ! ip link show tapb >/dev/null 2>&1; then
    echo "HATA: 'tapa' ve 'tapb' sanal ağ kartları açık değil!"
    echo "Lütfen önce şu komutu çalıştırın:"
    echo "  sudo \"$SCRIPT_DIR/setup_tap.sh\""
    exit 1
fi

if [[ ! -f "$VIDEO_FILE" ]]; then
    "$SCRIPT_DIR/generate_test_video.sh"
fi

if [[ ! -f "$PROJECT_DIR/src/libag_benzetimi.so" ]]; then
    "$SCRIPT_DIR/build_metrics.sh"
fi

source "$OMNET_DIR/setenv" -q
source "$INET_DIR/setenv" -q
set -u

VIDEO_START_FLAG="/tmp/omnet_video_start.flag"
rm -f "$VIDEO_START_FLAG"

FFMPEG_PID=""
VLC_PID=""
cleanup() {
    if [[ -n "$FFMPEG_PID" ]]; then
        pkill -P "$FFMPEG_PID" 2>/dev/null || true
        kill "$FFMPEG_PID" 2>/dev/null || true
        wait "$FFMPEG_PID" 2>/dev/null || true
    fi
    if [[ -n "$VLC_PID" ]]; then
        kill "$VLC_PID" 2>/dev/null || true
        wait "$VLC_PID" 2>/dev/null || true
    fi
    rm -f "$VIDEO_START_FLAG"
}
trap cleanup EXIT INT TERM

echo "=============================================================================="
echo " Senaryo : $SCENARIO  |  Arayüz: $UI_MODE"
echo " Zaman   : 0-5 sn Warm-up  |  5-60 sn Canlı Video  |  (Arızalıysa t = 20 sn)"
echo "=============================================================================="

if [[ "$LAUNCH_VLC" -eq 1 ]]; then
    echo "[1/3] Gerçek VLC Media Player başlatılıyor (udp://@10.20.1.1:5004, Buffer=400ms)..."
    vlc --network-caching=400 --no-video-title-show \
        "udp://@10.20.1.1:5004" >/dev/null 2>&1 &
    VLC_PID=$!
else
    echo "[1/3] Headless mod (--no-vlc): VLC penceresi açılmadan ölçüm yapılacak..."
fi

echo "[2/3] Simülasyon saati t = 5.0 sn'ye ulaştığı anda FFmpeg yayını otomatik başlayacak..."
(
    while [[ ! -f "$VIDEO_START_FLAG" ]]; do
        sleep 0.05
    done
    echo ">>> [Simülasyon t = 5.0s] FFmpeg canlı H.264 yayını başladı (10.20.1.100:5004) <<<"
    exec ffmpeg -re -stream_loop -1 -hide_banner -loglevel error \
        -i "$VIDEO_FILE" \
        -c:v copy -f mpegts -mpegts_flags +resend_headers \
        "udp://10.20.1.100:5004?pkt_size=1316"
) &
FFMPEG_PID=$!

echo "[3/3] OMNeT++ simülasyonu başlatılıyor..."
if [[ "$UI_MODE" == "Qtenv" ]]; then
    echo ">>> ÖNEMLİ: Qtenv açılınca pencereleri yan yana koyup üstteki üçlü yeşil ok 'Express (F7)' tuşuna basın! <<<"
fi

cd "$PROJECT_DIR"
"$OMNET_DIR/bin/opp_run_release" -u "$UI_MODE" \
    -c "$SCENARIO" \
    --image-path="$INET_DIR/images" \
    -l "$INET_DIR/src/INET" \
    -l "$PROJECT_DIR/src/ag_benzetimi" \
    -n "$PROJECT_DIR/ned:$INET_DIR/src" \
    -f "$INI_FILE"

SCA_FILE="$PROJECT_DIR/results/small/${SCENARIO}-#0.sca"
if [[ -f "$SCA_FILE" ]]; then
    echo ""
    echo "================ 4 KATMANLI (8 METRİK) ÖLÇÜM ÖZETİ ($SCENARIO) ================"
    grep "^scalar SmallBgpOspfTopology.metricsRecorder " "$SCA_FILE" | \
        sed 's/scalar SmallBgpOspfTopology.metricsRecorder /  /'
    echo "==============================================================================="
fi
