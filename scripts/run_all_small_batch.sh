#!/usr/bin/env bash
# ==============================================================================
# Görev 5 Toplu Çalıştırıcı: Küçük Topoloji (8 Yönlendirici) — Tüm 7 Konfigürasyon
# (Senaryo 1A, 1B, 1C + Senaryo 2, 3, 4, 5 — her biri 60 sn gerçek zamanlı)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
RUNNER="$SCRIPT_DIR/run_gorev5_small_scenarios.sh"

SCENARIOS=(
    "S1_LowTimers"
    "S1_DefaultTimers"
    "S1_HighTimers"
    "S2_OSPF_LinkFailure"
    "S3_eBGP_LinkFailure"
    "S4_OSPF_NodeFailure"
    "S5_eBGP_NodeFailure"
)

mkdir -p "$PROJECT_DIR/results/small"

TOTAL="${#SCENARIOS[@]}"
IDX=0
for SCEN in "${SCENARIOS[@]}"; do
    IDX=$((IDX + 1))
    echo ""
    echo "##############################################################################"
    echo "# [$IDX / $TOTAL] BAŞLATILIYOR: $SCEN (60 sn canlı FFmpeg -> OMNeT++ ölçümü)"
    echo "##############################################################################"
    "$RUNNER" "$SCEN" --no-vlc
    sleep 1
done

echo ""
echo "=============================================================================="
echo " TÜM KÜÇÜK TOPOLOJİ SENARYOLARI TAMAMLANDI! (results/small/)"
echo "=============================================================================="
ls -lh "$PROJECT_DIR/results/small/"*.sca "$PROJECT_DIR/results/small/"*.vec
