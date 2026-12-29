#!/usr/bin/env bash
# ==============================================================================
# Tek Paket Görsel İnceleme Laboratuvarı (OMNeT++ Qtenv + FES Adım Adım İzleme)
# Saniyede sadece 1 adet 1316 baytlık UDP video paketi gönderir ki Qtenv içinde
# F4 (Step) veya F5 (Slow Run) ile paketin uğradığı her alt modülü ve FES listesini
# ağır çekimde gözünle izleyebilesin!
# ==============================================================================
set -eo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
OMNET_DIR="${OMNET_DIR:-$HOME/omnetpp-workspace/omnetpp-6.5.0}"
INET_DIR="${INET_DIR:-$HOME/omnetpp-workspace/inet-4.7.0}"

if ! ip link show tapa >/dev/null 2>&1 || ! ip link show tapb >/dev/null 2>&1; then
    echo "HATA: Önce 'sudo $SCRIPT_DIR/setup_tap.sh' çalıştırılmalı."
    exit 1
fi

source "$OMNET_DIR/setenv" -q
source "$INET_DIR/setenv" -q
set -u

SENDER_PID=""
RX_PID=""
cleanup() {
    [[ -n "$SENDER_PID" ]] && kill "$SENDER_PID" 2>/dev/null || true
    [[ -n "$RX_PID" ]] && kill "$RX_PID" 2>/dev/null || true
}
trap cleanup EXIT INT TERM

# Alıcı tarafta 10.20.1.1:5004 soketini açık tut (Linux ICMP Port Unreachable dönmesin diye!)
python3 -c '
import socket
s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
s.bind(("10.20.1.1", 5004))
while True:
    data, addr = s.recvfrom(2048)
    print(f"[ALICI SOKET 10.20.1.1:5004] Simülasyondan çıkan paket teslim alındı! Boyut: {len(data)} bayt", flush=True)
' &
RX_PID=$!

# Her 1 saniyede 1 adet 1316 baytlık UDP video paketi gönder
python3 -c '
import socket, time
s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
i = 1
time.sleep(1.5)
while True:
    payload = (f"VIDEO_PAKET_{i:04d}_").encode() + b"V" * 1300
    s.sendto(payload[:1316], ("10.20.1.100", 5004))
    i += 1
    time.sleep(1.0)
' &
SENDER_PID=$!

echo "======================================================================"
echo " OMNeT++ Qtenv Görsel İnceleme Penceresi Açılıyor!"
echo " -> Önce üstteki yeşil 'Run (F5)' tuşuna 1-2 saniye basıp 'Stop (F8)' yap."
echo " -> Sonra 'Step (F4)' tuşuna her bastığında FES'ten TEK BİR OLAY çekilir!"
echo " -> router veya extVideoSource kutusuna ÇİFT TIKLAYARAK içindeki tüm"
echo "    küçük alt modülleri (tap, queue, mac, ethernet, ipv4, arp, natTable)"
echo "    ve kırmızı paketin aralarında nasıl zıpladığını canlı görebilirsin!"
echo "======================================================================"

cd "$PROJECT_DIR"
"$OMNET_DIR/bin/opp_run_release" -u Qtenv \
    --image-path="$INET_DIR/images" \
    -l "$INET_DIR/src/INET" \
    -n "$PROJECT_DIR/ned:$INET_DIR/src" \
    -f "$PROJECT_DIR/configs/gorev2_bridge.ini"
