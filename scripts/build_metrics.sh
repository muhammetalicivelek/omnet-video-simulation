#!/usr/bin/env bash
# ==============================================================================
# Görev 4: 4 Katmanlı (8 Zorunlu Metrik) C++ Ölçüm Kütüphanesi Derleyicisi
# Çıktı: omnet_proje/src/libag_benzetimi.so
# ==============================================================================
set -eo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
OMNET_DIR="${OMNET_DIR:-$HOME/omnetpp-workspace/omnetpp-6.5.0}"
INET_DIR="${INET_DIR:-$HOME/omnetpp-workspace/inet-4.7.0}"

source "$OMNET_DIR/setenv" -q
source "$INET_DIR/setenv" -q
set -u

cd "$PROJECT_DIR/src"
echo "[1/2] OMNeT++ Makefile oluşturuluyor (opp_makemake)..."
opp_makemake -f --deep -s -o ag_benzetimi \
    -P .. \
    -O out \
    -K INET_PROJ="$INET_DIR" \
    -DINET_IMPORT \
    -I'$(INET_PROJ)/src' \
    -L'$(INET_PROJ)/src' \
    -lINET

echo "[2/2] HybridMetricsRecorder C++ kütüphanesi (MODE=release) derleniyor..."
make MODE=release -j"$(nproc)"

echo "TAMAMLANDI! Üretilen kütüphane:"
ls -lh "$PROJECT_DIR/src/"*ag_benzetimi*
