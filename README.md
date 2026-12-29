# OMNeT++ / INET ile BGP & OSPF Destekli Hibrit Video İletim ve Ağ Performans Analizi

Bu proje, gerçek zamanlı çalışan dış dünya uygulamalarını (**FFmpeg** canlı H.264/MPEG-TS video vericisi ve **VLC Media Player** alıcısı) Linux sanal Ethernet arayüzleri (`tapa` ve `tapb`) ve **`inet::RealTimeScheduler`** üzerinden **OMNeT++ 6.5.0 / INET 4.7.0** simülasyon ortamına bağlayan hibrit (*Hardware/Software-in-the-Loop*) bir ağ benzetim sistemidir.

İki bağımsız Otonom Sistem (`AS 65001` ve `AS 65002`) içerisinde **OSPFv2 Area 0 (`0.0.0.0`)** ve kurumlar arasında yedekli **eBGP** protokolleri hiçbir statik yönlendirici rotası olmadan (`addStaticRoutes = false`) çalıştırılmış; `t = 20 sn` anında tetiklenen hat ve düğüm arızalarında yedek yola otomatik yakınsama (*failover*) ve canlı video deneyimi (QoE) ölçülmüştür.

---

## Topoloji Mimarileri

### 1. Küçük Ölçekli Topoloji (`8 Yönlendirici = 4 + 4`, 2 AS)
![Küçük Topoloji](charts/fig_topology_small_8r.png)

### 2. Büyük Ölçekli 3 Katmanlı İSS Topolojisi (`20 Yönlendirici = 10 + 10`, 34 Hat, 2 AS)
![Büyük Topoloji](charts/fig_topology_large_20r.png)

---

## 4 Katmanlı Pasif C++ Ölçüm Mimarisi (`HybridMetricsRecorder`)

`src/HybridMetricsRecorder.cc` (`cSimpleModule` + `cListener`), veri yoluna sıfır gecikme bindirerek OMNeT++ çekirdek sinyallerini pasif dinler ve NAT geçişi boyunca video paketlerini değişmez `packet->getTreeId()` kimliğiyle eşleştirir:

1. **Simülasyon Motoru:** `Real-Time Drift` ($|t_{\text{wall}} - t_{\text{sim}}|$)
2. **Kontrol Düzlemi (OSPF & eBGP):** `Protocol Overhead` (OSPF Proto 89 + BGP TCP 179 bayt/paket) ve `Route Convergence Time` (FIB yakınsama + video kurtulma süresi)
3. **Veri Düzlemi (QoS):** `Packet Loss Rate`, `End-to-End Delay` ve `Jitter` (`RFC 3550`)
4. **Uygulama / QoE (VLC 400 ms Playout Buffer):** `Stall Duration`, `Interruption Count` ve kök neden ayrımı (*Ağ Kaynaklı* vs. *Real-Time Drift Kaynaklı*)

---

## Deney Sonuçları (`0–60 sn`, `N = 3` Tekrar)

| Senaryo | Topoloji | Ort. Drift (`ms`) | Kontrol Yükü (`Paket` / `Bayt`) | FIB Yakınsama / Video Kurtulma (`sn`) | Paket Kaybı (`%`) | Ort. Gecikme (`ms`) | VLC Donma (`sn`) |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| **`S1_LowTimers`** *(Arıza Yok)* | 8 / 20 Router | `17.8` / `29.2` | `2,633` / `9,074` | `0.00` / `0.00` | `%0.00` | `0.68` / `0.88` | `0.00 sn` |
| **`S1_DefaultTimers`** *(Arıza Yok)* | 8 / 20 Router | `14.9` / `31.5` | `1,093` / `5,422` | `0.00` / `0.00` | `%0.00` | `0.68` / `0.88` | `0.00 sn` |
| **`S1_HighTimers`** *(Arıza Yok)* | 8 / 20 Router | `13.0` / `27.9` | `869` / `4,802` | `0.00` / `0.00` | `%0.00` | `0.68` / `0.88` | `0.00 sn` |
| **`S2_OSPF_LinkFailure`** | 8 / 20 Router | `12.3` / `30.4` | `2,029` / `8,080` | `1.30` / `<0.01` | `%0.00` | `0.54` / `1.02` | `0.00 sn` |
| **`S4_OSPF_NodeFailure`** | 8 / 20 Router | `17.3` / `40.6` | `2,015` / `7,997` | `3.11` / `3.14` | `%5.83` | `0.54` / `1.01` | `3.10 sn` |
| **`S3_eBGP_LinkFailure`** | 8 / 20 Router | `16.4` / `30.4` | `2,281` / `8,728` | `5.30` / `5.35` | `%9.72` | `0.68` / `1.01` | `5.30 sn` |
| **`S5_eBGP_NodeFailure`** | 8 / 20 Router | `22.4` / `35.5` | `1,894` / `7,906` | `5.30` / `3.14` | `%5.88` | `0.54` / `1.08` | `3.05 sn` |

### Seçilmiş Performans Grafikleri (`opp_charttool`)

| OSPF vs. eBGP Yakınsama Süreleri | VLC Video Donma ve Kök Neden Analizi |
| :---: | :---: |
| ![Yakınsama](charts/03_ospf_vs_ebgp_convergence.png) | ![VLC Donma](charts/04_stall_duration_comparison.png) |

| Zamana Göre Paket Kaybı | Zamana Göre Uçtan Uca Gecikme |
| :---: | :---: |
| ![Paket Kaybı](charts/01_packet_loss_vs_time.png) | ![Gecikme](charts/02_end_to_end_delay_vs_time.png) |

---

## Ön Gereksinimler (Ubuntu / Debian Linux)

1. **Sistem Paketleri:**
   ```bash
   sudo apt update
   sudo apt install -y build-essential clang lld gdb bison flex perl python3 python3-venv \
       python3-numpy python3-pandas python3-matplotlib python3-scipy libpcap-dev \
       qt6-base-dev libqt6svg6-dev ffmpeg vlc iproute2 libxml2-utils
   ```
2. **OMNeT++ 6.5.0 ve INET 4.7.0 (`NetworkEmulationSupport` Açık):**
   - Betikler varsayılan olarak `$HOME/omnetpp-workspace/omnetpp-6.5.0` ve `$HOME/omnetpp-workspace/inet-4.7.0` yollarını kullanır (`OMNET_DIR` / `INET_DIR` ortam değişkenleriyle özelleştirilebilir).
   - INET derlenmeden önce TAP emülasyon desteği açılmalıdır:
     ```bash
     cd ~/omnetpp-workspace/inet-4.7.0
     source ~/omnetpp-workspace/omnetpp-6.5.0/setenv
     opp_featuretool enable NetworkEmulationSupport
     make makefiles && make -j$(nproc) MODE=release
     ```

---

## Kurulum ve Çalıştırma

```bash
# 1. Pasif C++ ölçüm kütüphanesini derle ve H.264 MPEG-TS test videosunu oluştur
./scripts/build_metrics.sh
./scripts/generate_test_video.sh

# 2. Linux sanal TAP arayüzlerini (tapa & tapb) kur (her açılışta 1 kez)
sudo ./scripts/setup_tap.sh

# 3. Canlı VLC + OMNeT++ Qtenv arayüzüyle senaryo izleme (açıldığında Express / F7'ye basın)
./scripts/run_gorev5_small_scenarios.sh S4_OSPF_NodeFailure --gui
./scripts/run_gorev6_large_scenarios.sh S5_eBGP_NodeFailure --gui

# 4. Toplu deney koşumu ve opp_charttool ile 6 grafiği yeniden üretme
./scripts/run_all_small_batch.sh
./scripts/run_all_large_batch.sh
./scripts/run_convergence_repeats.sh
./scripts/export_omnet_charts.sh
```

---

## Klasör Yapısı

```text
omnet_proje/
├── ned/        # SmallBgpOspfTopology (8R), LargeBgpOspfTopology (20R), SingleRouterBridge, HybridMetricsRecorder
├── src/        # HybridMetricsRecorder.h / .cc (4 katmanlı pasif C++ ölçüm motoru)
├── configs/    # OSPF Area 0, eBGP/iBGP, IPv4 adresleme XML'leri ve 5+ senaryolu .ini dosyaları
├── analysis/   # OMNeT++ 6.5.0 yerel analiz dosyası (proje_grafikleri.anf)
├── charts/     # opp_charttool çıktısı 6 zorunlu grafik (.png/.pdf) ve topoloji diyagramları
└── scripts/    # TAP kurulumu, C++ derleme, canlı VLC demo ve toplu deney betikleri
```
