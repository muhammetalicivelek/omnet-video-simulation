#!/usr/bin/env bash
# ==============================================================================
# Görev 6 Toplu Çalıştırıcı: Büyük Topoloji (20 Yönlendirici) — Tüm 7 Konfigürasyon
# (Deney A: S1_LowTimers, S1_DefaultTimers, S1_HighTimers +
#  Deney B: S2_OSPF_LinkFailure, S3_eBGP_LinkFailure, S4_OSPF_NodeFailure, S5_eBGP_NodeFailure)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
RUNNER="$SCRIPT_DIR/run_gorev6_large_scenarios.sh"

SCENARIOS=(
    "S1_LowTimers"
    "S1_DefaultTimers"
    "S1_HighTimers"
    "S2_OSPF_LinkFailure"
    "S3_eBGP_LinkFailure"
    "S4_OSPF_NodeFailure"
    "S5_eBGP_NodeFailure"
)

mkdir -p "$PROJECT_DIR/results/large"

TOTAL="${#SCENARIOS[@]}"
IDX=0
for SCEN in "${SCENARIOS[@]}"; do
    IDX=$((IDX + 1))
    echo ""
    echo "##############################################################################"
    echo "# [LARGE $IDX / $TOTAL] BAŞLATILIYOR: $SCEN (60 sn canlı FFmpeg -> OMNeT++)"
    echo "##############################################################################"
    "$RUNNER" "$SCEN" --no-vlc
    sleep 1
done

echo ""
echo "=============================================================================="
echo " TÜM BÜYÜK TOPOLOJİ SENARYOLARI TAMAMLANDI! (results/large/)"
echo "=============================================================================="
ls -lh "$PROJECT_DIR/results/large/"*.sca "$PROJECT_DIR/results/large/"*.vec
