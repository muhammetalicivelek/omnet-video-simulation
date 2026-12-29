#!/usr/bin/env bash
# ==============================================================================
# Sanal Linux TAP Arayüzleri Kurulum Betiği (tapa: Video Girişi, tapb: VLC Çıkışı)
# Kullanım: sudo ./scripts/setup_tap.sh
# ==============================================================================
set -euo pipefail

TARGET_USER="${SUDO_USER:-$USER}"

echo "[1/5] Varsa eski tapa/tapb arayüzleri temizleniyor..."
ip link del tapa 2>/dev/null || true
ip link del tapb 2>/dev/null || true

echo "[2/5] Kullanıcıya ($TARGET_USER) ait 'tapa' ve 'tapb' sanal Ethernet kartları oluşturuluyor..."
# 'user $TARGET_USER' sayesinde OMNeT++ (opp_run) root yetkisine gerek duymadan TAP kartlarını açabilir!
ip tuntap add mode tap dev tapa user "$TARGET_USER"
ip tuntap add mode tap dev tapb user "$TARGET_USER"

# Ubuntu Desktop NetworkManager'ın bu sanal kartlara müdahale etmesini engelle
if command -v nmcli >/dev/null 2>&1; then
    nmcli device set tapa managed no 2>/dev/null || true
    nmcli device set tapb managed no 2>/dev/null || true
fi

echo "[3/5] IPv4 adresleri atanıyor, gereksiz Linux multicast gürültüsü kapatılıyor ve kartlar aktif (UP) ediliyor..."
# tapa: Kaynak tarafı (AS 65001 giriş alt ağı: 10.10.1.0/24)
ip addr add 10.10.1.1/24 dev tapa
ip link set dev tapa multicast off allmulticast off up

# tapb: Alıcı/VLC tarafı (AS 65002 çıkış alt ağı: 10.20.1.0/24)
ip addr add 10.20.1.1/24 dev tapb
ip link set dev tapb multicast off allmulticast off up

echo "[4/5] Gereksiz IPv6 paketleri ve ters yol filtresi (rp_filter) kapatılıyor..."
sysctl -q -w net.ipv6.conf.tapa.disable_ipv6=1 || true
sysctl -q -w net.ipv6.conf.tapb.disable_ipv6=1 || true
sysctl -q -w net.ipv4.conf.all.rp_filter=0 || true
sysctl -q -w net.ipv4.conf.tapa.rp_filter=0 || true
sysctl -q -w net.ipv4.conf.tapb.rp_filter=0 || true

echo "[5/5] Video hedefi (10.20.1.100/32) için giriş yönlendiricisine (10.10.1.2) statik rota yazılıyor..."
# Bu rota sayesinde FFmpeg 10.20.1.100'e paket attığında Linux paketi 'tapa' üzerinden OMNeT++ içine teslim eder!
ip route replace 10.20.1.100/32 via 10.10.1.2 dev tapa

echo ""
echo "TAMAMLANDI! Arayüz durumu:"
ip -brief addr show dev tapa
ip -brief addr show dev tapb
ip route show 10.20.1.100/32
