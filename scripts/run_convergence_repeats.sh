#!/usr/bin/env bash
# ==============================================================================
# Görev 7 Çoklu Seed Tekrar Koşucusu (Grafik 3 İstatistiksel Güvenilirlik: N = 3)
# Mevcut run #0 sonuçlarının yanına run #1 ve run #2 (seed-set = 1, 2) ekler.
# ==============================================================================
set -eo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
OMNET_DIR="${OMNET_DIR:-$HOME/omnetpp-workspace/omnetpp-6.5.0}"
INET_DIR="${INET_DIR:-$HOME/omnetpp-workspace/inet-4.7.0}"
VIDEO_FILE="$PROJECT_DIR/media/test_stream.ts"

source "$OMNET_DIR/setenv" -q
source "$INET_DIR/setenv" -q
set -u

FAIL_SCENARIOS=(
    "S2_OSPF_LinkFailure"
    "S3_eBGP_LinkFailure"
    "S4_OSPF_NodeFailure"
    "S5_eBGP_NodeFailure"
)

run_one_rep() {
    local INI_FILE="$1"
    local SCEN="$2"
    local REP="$3"

    local FFMPEG_PID=""
    (
        sleep 5
        ffmpeg -re -stream_loop -1 -hide_banner -loglevel error \
            -i "$VIDEO_FILE" \
            -c:v copy -f mpegts -mpegts_flags +resend_headers \
            "udp://10.20.1.100:5004?pkt_size=1316"
    ) &
    FFMPEG_PID=$!

    cd "$PROJECT_DIR"
    "$OMNET_DIR/bin/opp_run_release" -u Cmdenv \
        -c "$SCEN" \
        --repeat=3 \
        -r "$REP" \
        --vector-recording=false \
        --image-path="$INET_DIR/images" \
        -l "$INET_DIR/src/INET" \
        -l "$PROJECT_DIR/src/ag_benzetimi" \
        -n "$PROJECT_DIR/ned:$INET_DIR/src" \
        -f "$INI_FILE" || true

    kill "$FFMPEG_PID" 2>/dev/null || true
    wait "$FFMPEG_PID" 2>/dev/null || true
    sleep 1
}

for TOPO in "small" "large"; do
    if [[ "$TOPO" == "small" ]]; then
        INI="$PROJECT_DIR/configs/gorev5_small_scenarios.ini"
    else
        INI="$PROJECT_DIR/configs/gorev6_large_scenarios.ini"
    fi
    for SCEN in "${FAIL_SCENARIOS[@]}"; do
        for REP in 1 2; do
            echo ">>> [Çoklu Seed Tekrarı] Topoloji=$TOPO | Senaryo=$SCEN | Tekrar(Seed)=#$REP <<<"
            run_one_rep "$INI" "$SCEN" "$REP"
        done
    done
done

echo "TAMAMLANDI: Tüm arıza senaryoları için N=3 çoklu seed (.sca) verileri üretildi!"
