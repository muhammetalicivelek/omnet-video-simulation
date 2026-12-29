#!/usr/bin/env bash
# ==============================================================================
# Görev 7: OMNeT++ 6.5.0 Yerel Analiz Dosyası (.anf) ve 6 Zorunlu Grafik Üreticisi
# (OMNeT++'ın kendi 'opp_charttool' motorunu kullanarak PNG ve PDF dışa aktarır)
# ==============================================================================
set -eo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
OMNET_DIR="${OMNET_DIR:-$HOME/omnetpp-workspace/omnetpp-6.5.0}"

source "$OMNET_DIR/setenv" -q
set -u

mkdir -p "$PROJECT_DIR/analysis" "$PROJECT_DIR/charts"

echo "[1/3] OMNeT++ 6.5.0 analiz dosyası (analysis/proje_grafikleri.anf) oluşturuluyor..."
python3 "$SCRIPT_DIR/build_anf_and_export_charts.py"

echo "[2/3] opp_charttool ile 6 zorunlu grafik yüksek çözünürlüklü PNG olarak dışa aktarılıyor..."
"$OMNET_DIR/bin/opp_charttool" imageexport \
    "$PROJECT_DIR/analysis/proje_grafikleri.anf" \
    -f png --dpi 220 --width 13.5 --height 6.8 \
    -d "../charts"

echo "[3/3] opp_charttool ile 6 zorunlu grafik vektörel PDF olarak dışa aktarılıyor..."
"$OMNET_DIR/bin/opp_charttool" imageexport \
    "$PROJECT_DIR/analysis/proje_grafikleri.anf" \
    -f pdf --width 13.5 --height 6.8 \
    -d "../charts"

echo ""
echo "=============================================================================="
echo " TÜM OMNeT++ GRAFİKLERİ ÜRETİLDİ! (charts/ ve analysis/proje_grafikleri.anf)"
echo "=============================================================================="
ls -lh "$PROJECT_DIR/charts/"
