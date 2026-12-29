#!/usr/bin/env bash
# ==============================================================================
# Sanal Linux TAP Arayüzleri Temizleme Betiği
# Kullanım: sudo ./scripts/teardown_tap.sh
# ==============================================================================
set -euo pipefail

ip link del tapa 2>/dev/null || true
ip link del tapb 2>/dev/null || true
echo "tapa ve tapb sanal arayüzleri başarıyla kaldırıldı."
