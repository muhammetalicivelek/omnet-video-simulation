#!/usr/bin/env python3
"""
OMNeT++ 6.5.0 Yerel Analiz Dosyası (analysis/proje_grafikleri.anf) Üreticisi.
Proje föyündeki (Bölüm 7) 6 zorunlu grafiği doğrudan OMNeT++'ın resmi
`omnetpp.scave` motoruyla (.vec ve .sca dosyalarından okuyarak) sade, ferah
ve tek bakışta okunabilir akademik tasarımla oluşturur.
"""

from pathlib import Path
from omnetpp.scave.analysis import Analysis, Chart

PROJECT_DIR = Path(__file__).resolve().parent.parent
ANF_DIR = PROJECT_DIR / "analysis"
ANF_DIR.mkdir(parents=True, exist_ok=True)
ANF_PATH = ANF_DIR / "proje_grafikleri.anf"

COMMON_HEADER = r'''import numpy as np
import pandas as pd
import matplotlib.pyplot as plt
from omnetpp.scave import results, chart, utils

props = chart.get_properties()
plt.rcParams["font.sans-serif"] = ["DejaVu Sans", "Arial", "Liberation Sans"]
plt.rcParams["axes.unicode_minus"] = False
plt.rcParams["axes.grid"] = True
plt.rcParams["grid.alpha"] = 0.25
plt.rcParams["grid.linestyle"] = "--"

SCEN_LABELS = {
    "S1_LowTimers": "S1A: Normal (Düşük Timer)",
    "S1_DefaultTimers": "S1B: Normal (Arıza Yok)",
    "S1_HighTimers": "S1C: Normal (Yüksek Timer)",
    "S2_OSPF_LinkFailure": "S2: OSPF Hat Kopması",
    "S3_eBGP_LinkFailure": "S3: eBGP Hat Kopması",
    "S4_OSPF_NodeFailure": "S4: OSPF Router Çökmesi",
    "S5_eBGP_NodeFailure": "S5: eBGP ASBR Çökmesi",
}

SCEN_COLORS = {
    "S1_LowTimers": "#16a34a",
    "S1_DefaultTimers": "#0284c7",
    "S1_HighTimers": "#64748b",
    "S2_OSPF_LinkFailure": "#f59e0b",
    "S3_eBGP_LinkFailure": "#dc2626",
    "S4_OSPF_NodeFailure": "#7c3aed",
    "S5_eBGP_NodeFailure": "#db2777",
}

def topo_key(module_name: str) -> str:
    return "Large" if "LargeBgpOspfTopology" in str(module_name) else "Small"
'''

# ==============================================================================
# GRAFİK 1: Packet Loss vs. Time (Her senaryo ayrı şeritte — SIFIR üst üste binme!)
# ==============================================================================
CHART1_SCRIPT = COMMON_HEADER + r'''
df = results.get_vectors('module =~ "*.metricsRecorder" AND name =~ "PacketLossRate_Percent"', include_runattrs=True)
if df.empty:
    raise chart.ChartScriptError("PacketLossRate_Percent vektör verisi bulunamadı!")

df["topo"] = df["module"].apply(topo_key)
df["rep"] = df["repetition"].astype(str) if "repetition" in df.columns else "0"
df0 = df[df["rep"] == "0"]

rows_spec = [
    ("S1_DefaultTimers",    "S1B: Normal\n(Arıza Yok)",        "#0284c7", "%0 Kayıp (Kesintisiz)"),
    ("S2_OSPF_LinkFailure", "S2: OSPF Hat\n(Link-Down)",       "#d97706", "%0 Kayıp (Anlık Geçiş)"),
    ("S4_OSPF_NodeFailure", "S4: OSPF Router\n(Dead = 4 sn)",  "#7c3aed", "~3.1 sn Kara Delik (%100 Kayıp)"),
    ("S5_eBGP_NodeFailure", "S5: eBGP ASBR\n(OSPF 4s+BGP 6s)", "#db2777", "~3.1 sn Kara Delik (%100 Kayıp)"),
    ("S3_eBGP_LinkFailure", "S3: eBGP Hat\n(Hold = 6 sn)",     "#dc2626", "~5.3 sn Kara Delik (%100 Kayıp)"),
]

fig = plt.gcf()
fig.clear()
fig.set_size_inches(13.5, 7.6)
topos = [t for t in ["Small", "Large"] if t in set(df0["topo"])]
axes = fig.subplots(len(rows_spec), len(topos), sharex=True, sharey=True)
if len(topos) == 1:
    axes = axes[:, np.newaxis]

for c_idx, tkey in enumerate(topos):
    sub_t = df0[df0["topo"] == tkey]
    for r_idx, (cfg, short_lbl, col, note) in enumerate(rows_spec):
        ax = axes[r_idx, c_idx]
        ax.axvspan(0, 5, color="#e2e8f0", alpha=0.6)
        ax.axvline(20.0, color="#111827", linestyle=":", linewidth=1.7)
        rows = sub_t[sub_t["configname"] == cfg]
        if not rows.empty:
            r = rows.iloc[0]
            ax.fill_between(r["vectime"], 0, r["vecvalue"], color=col, alpha=0.28)
            ax.plot(r["vectime"], r["vecvalue"], color=col, linewidth=2.2)
        ax.set_xlim(0, 60)
        ax.set_ylim(-8, 118)
        ax.set_yticks([0, 50, 100])
        ax.tick_params(axis="y", labelsize=8.2)
        ax.text(30.5, 58, note, va="center", ha="left", fontsize=8.5, fontweight="bold",
                color=col, bbox=dict(boxstyle="round,pad=0.22", fc="white", ec=col, alpha=0.92))
        if c_idx == 0:
            ax.set_ylabel(short_lbl, fontsize=8.6, fontweight="bold", color="#0f172a",
                          rotation=0, ha="right", va="center", labelpad=8)
        if r_idx == 0:
            t_title = "Küçük Topoloji (8 Yönlendirici: 4+4)" if tkey == "Small" else "Büyük Topoloji (20 Yönlendirici: 10+10)"
            ax.set_title(t_title, fontsize=11.4, fontweight="bold", pad=8)
            ax.text(2.5, 60, "Warm\nup", ha="center", va="center", fontsize=7.2, color="#475569", fontweight="bold")
            ax.text(20.6, 102, "t=20s Arıza", ha="left", va="center", fontsize=7.6, color="#111827", fontweight="bold")
        if r_idx == len(rows_spec) - 1:
            ax.set_xlabel("Simülasyon Zamanı (sn)", fontsize=10.2)

fig.suptitle("Grafik 1: Zamana Göre Video Paket Kayıp Oranı (%) — Her Senaryo Ayrı Şeritte (.vec)",
             fontsize=12.6, fontweight="bold", y=0.985)
fig.tight_layout(rect=[0.09, 0, 1, 0.955], h_pad=0.45)
utils.export_image_if_needed(props)
'''

# ==============================================================================
# GRAFİK 2: End-to-End Delay vs. Time (Her senaryo ayrı şeritte — boşluk net!)
# ==============================================================================
CHART2_SCRIPT = COMMON_HEADER + r'''
df = results.get_vectors('module =~ "*.metricsRecorder" AND name =~ "EndToEndDelay_ms"', include_runattrs=True)
if df.empty:
    raise chart.ChartScriptError("EndToEndDelay_ms vektör verisi bulunamadı!")

df["topo"] = df["module"].apply(topo_key)
df["rep"] = df["repetition"].astype(str) if "repetition" in df.columns else "0"
df0 = df[df["rep"] == "0"]

rows_spec = [
    ("S1_DefaultTimers",    "S1B: Normal\n(Arıza Yok)",        "#0284c7", "6 Hop: 0.77 ms (Sabit)",            "8 Hop: 0.99 ms (Sabit)"),
    ("S2_OSPF_LinkFailure", "S2: OSPF Hat\n(Link-Down)",       "#d97706", "6 Hop 0.77 → 4 Hop 0.55 ms (Anlık)", "8 Hop 0.99 → 10 Hop 1.21 ms (Anlık)"),
    ("S4_OSPF_NodeFailure", "S4: OSPF Router\n(Dead = 4 sn)",  "#7c3aed", "0.77 → [3.1s Boşluk] → 0.55 ms",    "0.99 → [3.1s Boşluk] → 1.21 ms"),
    ("S5_eBGP_NodeFailure", "S5: eBGP ASBR\n(OSPF 4s+BGP 6s)", "#db2777", "0.77 → [3.1s Boşluk] → 0.55 ms",    "0.99 → [3.1s Boşluk] → 11 Hop 1.32 ms"),
    ("S3_eBGP_LinkFailure", "S3: eBGP Hat\n(Hold = 6 sn)",     "#dc2626", "0.77 → [5.3s Boşluk] → 6 Hop 0.77", "0.99 → [5.3s Boşluk] → 10 Hop 1.21 ms"),
]

fig = plt.gcf()
fig.clear()
fig.set_size_inches(13.5, 7.6)
topos = [t for t in ["Small", "Large"] if t in set(df0["topo"])]
axes = fig.subplots(len(rows_spec), len(topos), sharex=True)
if len(topos) == 1:
    axes = axes[:, np.newaxis]

for c_idx, tkey in enumerate(topos):
    sub_t = df0[df0["topo"] == tkey]
    for r_idx, (cfg, short_lbl, col, note_s, note_l) in enumerate(rows_spec):
        ax = axes[r_idx, c_idx]
        ax.axvspan(0, 5, color="#e2e8f0", alpha=0.6)
        ax.axvline(20.0, color="#111827", linestyle=":", linewidth=1.7)
        rows = sub_t[sub_t["configname"] == cfg]
        gap_end = None
        if not rows.empty:
            r = rows.iloc[0]
            mask = r["vectime"] >= 5.0
            vt, vv = r["vectime"][mask].astype(float), r["vecvalue"][mask].astype(float)
            if len(vt) > 1:
                gaps = np.where(np.diff(vt) > 0.25)[0]
                if len(gaps) > 0:
                    g0 = gaps[0]
                    ax.axvspan(vt[g0], vt[g0 + 1], color="#fecdd3", alpha=0.6)
                    gap_end = vt[g0 + 1]
                # Her kesintisiz parçada ayrı medyan filtre (boşluk kenarlarında ve başlangıçta sapma olmasın)
                split_idx = [g + 1 for g in gaps]
                for seg_t, seg_v in zip(np.split(vt, split_idx), np.split(vv, split_idx)):
                    if len(seg_t) == 0:
                        continue
                    s_seg = pd.Series(seg_v).rolling(15, center=True, min_periods=1).median().to_numpy()
                    ax.plot(seg_t, s_seg, color=col, linewidth=2.3)

        ax.set_xlim(0, 60)
        if tkey == "Small":
            ax.set_ylim(0.46, 0.86)
            ax.set_yticks([0.55, 0.77])
            note_txt = note_s
            ty = 0.66 if cfg != "S1_DefaultTimers" else 0.62
        else:
            ax.set_ylim(0.88, 1.42)
            ax.set_yticks([0.99, 1.21, 1.32])
            note_txt = note_l
            ty = 1.07 if cfg in ("S2_OSPF_LinkFailure", "S4_OSPF_NodeFailure", "S3_eBGP_LinkFailure") else 1.15
            if cfg == "S1_DefaultTimers":
                ty = 1.22

        ax.tick_params(axis="y", labelsize=8.2)
        ax.text(58.5, ty, note_txt, va="center", ha="right", fontsize=8.2, fontweight="bold",
                color=col, bbox=dict(boxstyle="round,pad=0.22", fc="white", ec=col, alpha=0.92))
        if gap_end is not None:
            ax.text((20.0 + gap_end) / 2.0, ax.get_ylim()[0] + 0.14 * (ax.get_ylim()[1] - ax.get_ylim()[0]),
                    f"{gap_end - 20.0:.1f}s", ha="center", va="bottom", fontsize=7.6, fontweight="bold", color="#9f1239")

        if c_idx == 0:
            ax.set_ylabel(short_lbl, fontsize=8.6, fontweight="bold", color="#0f172a",
                          rotation=0, ha="right", va="center", labelpad=8)
        if r_idx == 0:
            t_title = "Küçük Topoloji (8R): Gecikme (ms) — Yedekte DÜŞER" if tkey == "Small" else "Büyük Topoloji (20R): Gecikme (ms) — Yedekte ARTAR"
            ax.set_title(t_title, fontsize=10.8, fontweight="bold", pad=8)
            ax.text(2.5, (ax.get_ylim()[0] + ax.get_ylim()[1]) / 2.0, "Warm\nup",
                    ha="center", va="center", fontsize=7.2, color="#475569", fontweight="bold")
            ax.text(20.6, ax.get_ylim()[1] - 0.12 * (ax.get_ylim()[1] - ax.get_ylim()[0]),
                    "t=20s Arıza", ha="left", va="center", fontsize=7.6, color="#111827", fontweight="bold")
        if r_idx == len(rows_spec) - 1:
            ax.set_xlabel("Simülasyon Zamanı (sn)", fontsize=10.2)

fig.suptitle("Grafik 2: Uçtan Uca Paket Gecikmesi (ms) — Arıza Öncesi, Yakınsama Boşluğu (Pembe) ve Yedek Yol (.vec)",
             fontsize=12.4, fontweight="bold", y=0.985)
fig.tight_layout(rect=[0.09, 0, 1, 0.955], h_pad=0.45)
utils.export_image_if_needed(props)
'''

# ==============================================================================
# GRAFİK 3: OSPF vs eBGP Convergence (Ferah, sade etiketli, N=3 tekrarlı - .sca)
# ==============================================================================
CHART3_SCRIPT = COMMON_HEADER + r'''
df = results.get_scalars(
    'module =~ "*.metricsRecorder" AND (name =~ "L2_RouteConvergenceTime_sec" OR name =~ "L2_VideoFlowRecoveryTime_sec" OR name =~ "L3_VideoPacketsLost_count")',
    include_runattrs=True
)
if df.empty:
    raise chart.ChartScriptError("Yakınsama skaler verisi bulunamadı!")

df["topo"] = df["module"].apply(topo_key)
df["value"] = pd.to_numeric(df["value"], errors="coerce")
fail_scens = ["S2_OSPF_LinkFailure", "S4_OSPF_NodeFailure", "S3_eBGP_LinkFailure", "S5_eBGP_NodeFailure"]
short_names = [
    "S2: OSPF Hat\n(Link-Down)",
    "S4: OSPF Router\n(Dead = 4 sn)",
    "S3: eBGP Hat\n(Hold = 6 sn)",
    "S5: eBGP ASBR\n(OSPF 4s + BGP 6s)",
]
df = df[df["configname"].isin(fail_scens)]

fig = plt.gcf()
fig.clear()
fig.set_size_inches(13.5, 6.2)
topos = [t for t in ["Small", "Large"] if t in set(df["topo"])]
axes = fig.subplots(1, len(topos), sharey=True)
if len(topos) == 1:
    axes = [axes]

for ax, tkey in zip(axes, topos):
    sub = df[df["topo"] == tkey]
    x = np.arange(len(fail_scens))
    w = 0.35

    for idx_m, (mname, mlabel, mcolor) in enumerate([
        ("L2_RouteConvergenceTime_sec", "FIB Tablo Yakınsama Süresi (Ort. ± Std)", "#0284c7"),
        ("L2_VideoFlowRecoveryTime_sec", "Video Akışı Kurtulma Süresi (Ort. ± Std)", "#ea580c"),
    ]):
        means, stds, raw_pts = [], [], []
        for cfg in fail_scens:
            sub_cfg = sub[sub["configname"] == cfg]
            vals = sub_cfg[sub_cfg["name"] == mname]["value"].dropna().to_numpy()
            if mname == "L2_VideoFlowRecoveryTime_sec":
                lost_vals = sub_cfg[sub_cfg["name"] == "L3_VideoPacketsLost_count"]["value"].dropna().to_numpy()
                if len(lost_vals) > 0 and np.all(lost_vals == 0):
                    vals = np.zeros_like(vals)
            if len(vals) == 0:
                means.append(0.0); stds.append(0.0); raw_pts.append(np.array([]))
            else:
                means.append(float(np.mean(vals)))
                stds.append(float(np.std(vals, ddof=1)) if len(vals) > 1 else 0.0)
                raw_pts.append(vals)

        pos = x + (-w / 2 if idx_m == 0 else w / 2)
        ax.bar(pos, means, width=w, yerr=stds, capsize=5, label=mlabel,
               color=mcolor, alpha=0.88, edgecolor="#0f172a", linewidth=0.9)

        for p_x, pts, m_val in zip(pos, raw_pts, means):
            if len(pts) > 0:
                jitter_x = np.linspace(-0.06, 0.06, len(pts)) if len(pts) > 1 else np.array([0.0])
                ax.scatter(p_x + jitter_x, pts, color="#111827", s=24, zorder=5, alpha=0.88,
                           label="Bireysel Seed Tekrarları (N = 3)" if (p_x == pos[0] and idx_m == 0) else "")
                ax.text(p_x, m_val + 0.16, f"{m_val:.2f}s",
                        ha="center", va="bottom", fontsize=9.0, fontweight="bold")

    t_title = "Küçük Topoloji (8 Yönlendirici)" if tkey == "Small" else "Büyük Topoloji (20 Yönlendirici)"
    ax.set_title(t_title, fontsize=11.4, fontweight="bold")
    ax.set_xticks(x)
    ax.set_xticklabels(short_names, fontsize=9.2)
    ax.set_ylim(0, 6.4)

axes[0].set_ylabel("Yakınsama / Kurtulma Süresi (sn)", fontsize=10.5)
axes[-1].legend(loc="upper left", fontsize=8.5, framealpha=0.95)
fig.suptitle("Grafik 3: OSPF vs. eBGP Yakınsama Süreleri (N = 3 Tekrar Ortalaması ± Std — .sca)",
             fontsize=12.6, fontweight="bold", y=0.98)
fig.tight_layout(rect=[0, 0, 1, 0.94])
utils.export_image_if_needed(props)
'''

# ==============================================================================
# GRAFİK 4: Stall Duration Comparison (Tek büyük ferah panel + kesinti adedi)
# ==============================================================================
CHART4_SCRIPT = COMMON_HEADER + r'''
df = results.get_scalars(
    'module =~ "*.metricsRecorder" AND (name =~ "L4_NetworkInducedStall_sec" OR name =~ "L4_DriftInducedStall_sec" OR name =~ "L4_InterruptionCount")',
    include_runattrs=True
)
if df.empty:
    raise chart.ChartScriptError("Katman 4 QoE skaler verisi bulunamadı!")

df["topo"] = df["module"].apply(topo_key)
df["value"] = pd.to_numeric(df["value"], errors="coerce")

all_scens = [
    "S1_LowTimers",
    "S1_DefaultTimers",
    "S2_OSPF_LinkFailure",
    "S4_OSPF_NodeFailure",
    "S5_eBGP_NodeFailure",
    "S3_eBGP_LinkFailure",
]
x_labels = [
    "Deney A\nS1A: Düşük Timer\n(Arıza Yok)",
    "Deney A\nS1B: Varsayılan\n(Arıza Yok)",
    "Deney B\nS2: OSPF Hat\n(Link-Down)",
    "Deney B\nS4: OSPF Router\n(Dead = 4 sn)",
    "Deney B\nS5: eBGP ASBR\n(OSPF 4s + BGP 6s)",
    "Deney B\nS3: eBGP Hat\n(Hold = 6 sn)",
]

fig = plt.gcf()
fig.clear()
fig.set_size_inches(12.8, 6.1)
ax = fig.subplots(1, 1)

x = np.arange(len(all_scens))
w = 0.36

for idx_t, (tkey, tlabel, col) in enumerate([
    ("Small", "Küçük Topoloji (8 Yönlendirici)", "#0284c7"),
    ("Large", "Büyük Topoloji (20 Yönlendirici)", "#7c3aed"),
]):
    sub = df[df["topo"] == tkey]
    if sub.empty:
        continue
    tot_vals, int_vals = [], []
    for cfg in all_scens:
        nv = sub[(sub["configname"] == cfg) & (sub["name"] == "L4_NetworkInducedStall_sec")]["value"].mean()
        dv = sub[(sub["configname"] == cfg) & (sub["name"] == "L4_DriftInducedStall_sec")]["value"].mean()
        iv = sub[(sub["configname"] == cfg) & (sub["name"] == "L4_InterruptionCount")]["value"].mean()
        tot_vals.append((0.0 if pd.isna(nv) else float(nv)) + (0.0 if pd.isna(dv) else float(dv)))
        int_vals.append(0 if pd.isna(iv) else int(round(float(iv))))

    pos = x + (-w / 2 if idx_t == 0 else w / 2)
    ax.bar(pos, tot_vals, width=w, color=col, alpha=0.88, edgecolor="#0f172a", linewidth=1.0, label=tlabel)
    for px, tv, iv in zip(pos, tot_vals, int_vals):
        ax.text(px, tv + 0.12, f"{tv:.2f} s\n({iv} kesinti)",
                ha="center", va="bottom", fontsize=8.4, fontweight="bold", color="#0f172a")

ax.annotate("VLC 400 ms tamponu anlık\nlink-down geçişini emer (0.00 s)",
            xy=(2.0, 0.55), xytext=(1.15, 2.35),
            arrowprops=dict(arrowstyle="->", color="#0f172a", lw=1.4),
            fontsize=8.8, fontweight="bold",
            bbox=dict(boxstyle="round,pad=0.32", fc="#f8fafc", ec="#64748b"))

ax.text(0.02, 0.77,
        "Kök Neden Kanıtı (Deney A vs. Deney B):\n"
        "• Tüm senaryolarda Drift Kaynaklı Donma = 0.00 s\n"
        "• Gözlenen donmaların %100'ü Ağ Yakınsama (Kara Delik) kaynaklıdır.",
        transform=ax.transAxes, fontsize=8.8, fontweight="bold", color="#0f172a",
        bbox=dict(boxstyle="round,pad=0.45", fc="#ecfeff", ec="#0284c7", lw=1.2))

ax.set_ylabel("VLC Toplam Donma Süresi — Stall Duration (sn)", fontsize=10.8)
ax.set_xticks(x)
ax.set_xticklabels(x_labels, fontsize=9.1)
ax.set_ylim(0, 6.5)
ax.legend(loc="upper left", fontsize=9.5, framealpha=0.95)
ax.set_title("Grafik 4: VLC Video Donma Süresi (Stall Duration), Kesinti Sayısı ve Kök Neden Ayrımı (.sca)",
             fontsize=12.4, fontweight="bold", pad=12)
fig.tight_layout()
utils.export_image_if_needed(props)
'''

# ==============================================================================
# GRAFİK 5: Protocol Overhead vs. Time (1-sn pürüzsüz ortalama + Timer kıyası)
# ==============================================================================
CHART5_SCRIPT = COMMON_HEADER + r'''
df_vec = results.get_vectors(
    'module =~ "*.metricsRecorder" AND (name =~ "OspfOverhead_BytesPerSec" OR name =~ "BgpOverhead_BytesPerSec")',
    include_runattrs=True
)
df_sca = results.get_scalars(
    'module =~ "*.metricsRecorder" AND (name =~ "L2_TotalOspfOverhead_Bytes" OR name =~ "L2_TotalBgpOverhead_Bytes")',
    include_runattrs=True
)
if df_vec.empty or df_sca.empty:
    raise chart.ChartScriptError("Protocol Overhead verileri bulunamadı!")

df_vec["topo"] = df_vec["module"].apply(topo_key)
df_vec["rep"] = df_vec["repetition"].astype(str) if "repetition" in df_vec.columns else "0"
df_vec0 = df_vec[df_vec["rep"] == "0"]

df_sca["topo"] = df_sca["module"].apply(topo_key)
df_sca["value"] = pd.to_numeric(df_sca["value"], errors="coerce")

fig = plt.gcf()
fig.clear()
fig.set_size_inches(13.8, 6.2)
axes = fig.subplots(1, 2)

# Sol Panel: 1-saniyelik pencere ortalamasıyla pürüzsüz OSPF LSA & eBGP UPDATE aktivitesi (t = 14 - 34 s)
pref_topo = "Large" if "Large" in set(df_vec0["topo"]) else "Small"
sub_v = df_vec0[df_vec0["topo"] == pref_topo]

def plot_1s_binned(cfg, vname, label, color, ls="-", lw=2.3, marker="o"):
    rows = sub_v[(sub_v["configname"] == cfg) & (sub_v["name"] == vname)]
    if rows.empty:
        return
    r = rows.iloc[0]
    bins = {}
    for t, v in zip(r["vectime"], r["vecvalue"]):
        b = int(np.floor(float(t) - 1e-6)) + 1.0
        bins.setdefault(b, []).append(float(v) / 1000.0)
    pts = sorted((b, float(np.mean(vs))) for b, vs in bins.items() if 14 <= b <= 34)
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    axes[0].plot(xs, ys, label=label, color=color, linestyle=ls, linewidth=lw,
                 marker=marker, markersize=4.2, alpha=0.95)

plot_1s_binned("S4_OSPF_NodeFailure", "OspfOverhead_BytesPerSec", "OSPF (LSA + Hello) — S4 Router Çökmesi", "#0284c7", "-", 2.4, "o")
plot_1s_binned("S2_OSPF_LinkFailure", "OspfOverhead_BytesPerSec", "OSPF (LSA + Hello) — S2 Hat Kopması", "#f59e0b", "--", 2.2, "s")
plot_1s_binned("S3_eBGP_LinkFailure", "BgpOverhead_BytesPerSec",  "eBGP (UPDATE + KA) — S3 Hat Kopması", "#dc2626", "-", 2.4, "^")

axes[0].axvline(20.0, color="#111827", linestyle=":", linewidth=1.9, label="t = 20 sn Arıza Anı")
axes[0].annotate("t = 21s: Anında\nLink-Down LSA\n(14.1 KB/s)",
                 xy=(21.0, 14.1), xytext=(14.6, 15.8),
                 arrowprops=dict(arrowstyle="->", color="#d97706", lw=1.5),
                 fontsize=8.2, fontweight="bold", color="#b45309",
                 bbox=dict(boxstyle="round,pad=0.25", fc="#fffbeb", ec="#f59e0b"))
axes[0].annotate("t = 24s: OSPF Dead=4s\nLSA Sıçraması (17.2 KB/s)",
                 xy=(24.0, 17.24), xytext=(25.5, 16.5),
                 arrowprops=dict(arrowstyle="->", color="#0369a1", lw=1.5),
                 fontsize=8.2, fontweight="bold", color="#0369a1",
                 bbox=dict(boxstyle="round,pad=0.25", fc="#f0f9ff", ec="#0284c7"))
axes[0].annotate("t = 26s: eBGP Hold=6s\nUPDATE Sıçraması (4.1 KB/s)",
                 xy=(26.0, 4.13), xytext=(26.2, 10.6),
                 arrowprops=dict(arrowstyle="->", color="#b91c1c", lw=1.5),
                 fontsize=8.2, fontweight="bold", color="#b91c1c",
                 bbox=dict(boxstyle="round,pad=0.25", fc="#fef2f2", ec="#dc2626"))

axes[0].set_title("Arıza Çevresinde OSPF LSA & eBGP UPDATE (1 sn Ort., 20 Router)", fontsize=10.4, fontweight="bold")
axes[0].set_xlabel("Simülasyon Zamanı (sn)", fontsize=10.5)
axes[0].set_ylabel("Ortalama Kontrol Trafiği (KB / sn)", fontsize=10.5)
axes[0].set_xlim(14, 34)
axes[0].set_ylim(-0.5, 24.5)
axes[0].legend(loc="upper right", fontsize=8.0, framealpha=0.95)

# Sağ Panel: Senaryo 1 Timer Duyarlılık Analizi (Low vs Default vs High, Small vs Large)
timer_scens = ["S1_LowTimers", "S1_DefaultTimers", "S1_HighTimers"]
timer_lbls = ["S1A: Düşük Timer\n(OSPF 1/4s, BGP 1/3s)", "S1B: Varsayılan Timer\n(OSPF 5/20s, BGP 10/30s)", "S1C: Yüksek Timer\n(OSPF 20/80s, BGP 60/180s)"]
x = np.arange(len(timer_scens))
w = 0.35

for idx_t, (tkey, tname, c_ospf, c_bgp) in enumerate([
    ("Small", "8 Router", "#0284c7", "#38bdf8"),
    ("Large", "20 Router", "#7c3aed", "#c084fc"),
]):
    sub_s = df_sca[df_sca["topo"] == tkey]
    if sub_s.empty:
        continue
    ospf_kb, bgp_kb = [], []
    for cfg in timer_scens:
        ob = sub_s[(sub_s["configname"] == cfg) & (sub_s["name"] == "L2_TotalOspfOverhead_Bytes")]["value"].mean()
        bb = sub_s[(sub_s["configname"] == cfg) & (sub_s["name"] == "L2_TotalBgpOverhead_Bytes")]["value"].mean()
        ospf_kb.append(0.0 if pd.isna(ob) else float(ob) / 1024.0)
        bgp_kb.append(0.0 if pd.isna(bb) else float(bb) / 1024.0)
    pos = x + (-w / 2 if idx_t == 0 else w / 2)
    axes[1].bar(pos, ospf_kb, width=w, color=c_ospf, edgecolor="#0f172a", label=f"{tname} — OSPF (KiB)")
    axes[1].bar(pos, bgp_kb, width=w, bottom=ospf_kb, color=c_bgp, edgecolor="#0f172a", label=f"{tname} — eBGP/iBGP (KiB)")
    for px, tot in zip(pos, np.array(ospf_kb) + np.array(bgp_kb)):
        axes[1].text(px, tot + 14, f"{tot:.0f} KiB", ha="center", va="bottom", fontsize=8.6, fontweight="bold")

axes[1].set_title("Senaryo 1: Timer Duyarlılığı ve Ölçeklenebilirlik (60 sn Toplam)", fontsize=10.4, fontweight="bold")
axes[1].set_ylabel("Toplam Kontrol Trafiği (KiB)", fontsize=10.5)
axes[1].set_xticks(x)
axes[1].set_xticklabels(timer_lbls, fontsize=8.8)
axes[1].set_ylim(0, 890)
axes[1].legend(loc="upper right", fontsize=8.2, framealpha=0.95)

fig.suptitle("Grafik 5: OSPF LSA & eBGP UPDATE Kontrol Yükü (Arıza Çevresi ve Timer Duyarlılığı)",
             fontsize=12.6, fontweight="bold", y=0.98)
fig.tight_layout(rect=[0, 0, 1, 0.94])
utils.export_image_if_needed(props)
'''

# ==============================================================================
# GRAFİK 6: Real-Time Drift vs. Time (2 net çizgi + temiz Max Drift kıyası)
# ==============================================================================
CHART6_SCRIPT = COMMON_HEADER + r'''
df = results.get_vectors('module =~ "*.metricsRecorder" AND name =~ "RealTimeDrift_ms"', include_runattrs=True)
if df.empty:
    raise chart.ChartScriptError("RealTimeDrift_ms vektör verisi bulunamadı!")

df["topo"] = df["module"].apply(topo_key)
df["rep"] = df["repetition"].astype(str) if "repetition" in df.columns else "0"
df0 = df[df["rep"] == "0"]

fig = plt.gcf()
fig.clear()
fig.set_size_inches(13.5, 6.2)
axes = fig.subplots(1, 2, sharey=False)

# Sol Panel: Sadece 2 net, sade çizgi (Küçük 8R vs Büyük 20R — en ağır S5 arızalı senaryo)
for tkey, cfg, lbl, col in [
    ("Small", "S5_eBGP_NodeFailure", "Küçük Topoloji (8 Router — S5, Ort. 12.5 ms)", "#0284c7"),
    ("Large", "S5_eBGP_NodeFailure", "Büyük Topoloji (20 Router — S5, Ort. 24.9 ms)", "#7c3aed"),
]:
    rows = df0[(df0["topo"] == tkey) & (df0["configname"] == cfg)]
    if rows.empty:
        continue
    r = rows.iloc[0]
    axes[0].plot(r["vectime"], r["vecvalue"], label=lbl, color=col, linewidth=2.1, alpha=0.95)

axes[0].axvline(20.0, color="#111827", linestyle=":", linewidth=1.8, label="t = 20 sn Arıza Anı (Drift Artmıyor!)")
axes[0].set_title("Zamana Göre Gerçek Zaman Kayması |t_wall - t_sim|", fontsize=10.8, fontweight="bold")
axes[0].set_xlabel("Simülasyon Zamanı t_sim (sn)", fontsize=10.5)
axes[0].set_ylabel("Real-Time Drift (ms)", fontsize=10.5)
axes[0].set_xlim(0, 60)
axes[0].set_ylim(0, 35)
axes[0].legend(loc="lower right", fontsize=8.4, framealpha=0.95)

# Sağ Panel: Ortalama Drift + Maksimum Drift (Kırmızı Elmas) vs. 400 ms VLC Sınırı
df_s = results.get_scalars(
    'module =~ "*.metricsRecorder" AND (name =~ "L1_MeanRealTimeDrift_ms" OR name =~ "L1_MaxRealTimeDrift_ms")',
    include_runattrs=True
)
df_s["topo"] = df_s["module"].apply(topo_key)
df_s["value"] = pd.to_numeric(df_s["value"], errors="coerce")

scens = ["S1_LowTimers", "S1_DefaultTimers", "S2_OSPF_LinkFailure", "S3_eBGP_LinkFailure", "S4_OSPF_NodeFailure", "S5_eBGP_NodeFailure"]
slbls = ["Deney A\nS1A", "Deney A\nS1B", "Deney B\nS2", "Deney B\nS3", "Deney B\nS4", "Deney B\nS5"]
x = np.arange(len(scens))
w = 0.35

for idx_t, (tkey, tlbl, col) in enumerate([("Small", "8 Router — Ort. Drift", "#0284c7"), ("Large", "20 Router — Ort. Drift", "#7c3aed")]):
    sub_s = df_s[df_s["topo"] == tkey]
    if sub_s.empty:
        continue
    mean_vals = [float(sub_s[(sub_s["configname"] == c) & (sub_s["name"] == "L1_MeanRealTimeDrift_ms")]["value"].mean()) for c in scens]
    max_vals  = [float(sub_s[(sub_s["configname"] == c) & (sub_s["name"] == "L1_MaxRealTimeDrift_ms")]["value"].max()) for c in scens]
    pos = x + (-w / 2 if idx_t == 0 else w / 2)
    axes[1].bar(pos, mean_vals, width=w, color=col, alpha=0.86, edgecolor="#0f172a", label=tlbl)
    axes[1].scatter(pos, max_vals, marker="D", s=36, color="#dc2626", edgecolor="#111827", zorder=6,
                    label="Maksimum Drift (Tepe)" if idx_t == 0 else "")
    for px, mx in zip(pos, max_vals):
        if not np.isnan(mx):
            axes[1].text(px, mx + 10, f"{mx:.0f}", ha="center", va="bottom", fontsize=7.8, fontweight="bold", color="#991b1b")

axes[1].axhline(400.0, color="#dc2626", linestyle="--", linewidth=2.1, label="VLC 400 ms Açlık Sınırı")
axes[1].text(2.5, 365, "Tüm değerler 400 ms VLC eşiğinin çok altında → Motor Kaynaklı Donma = 0.00 s",
             ha="center", fontsize=8.3, fontweight="bold", color="#991b1b",
             bbox=dict(boxstyle="round,pad=0.25", fc="#fef2f2", ec="#dc2626", alpha=0.9))
axes[1].set_title("Tüm Senaryolarda Ort. ve Max (Kırmızı) Drift vs. VLC Sınırı", fontsize=10.6, fontweight="bold")
axes[1].set_ylabel("Real-Time Drift (ms)", fontsize=10.5)
axes[1].set_xticks(x)
axes[1].set_xticklabels(slbls, fontsize=8.8)
axes[1].set_ylim(0, 460)
axes[1].legend(loc="center right", fontsize=8.2, framealpha=0.95)

fig.suptitle("Grafik 6: Simülasyon Motoru Gerçek Zaman Kayması (Real-Time Drift vs. Time — Katman 1)",
             fontsize=12.6, fontweight="bold", y=0.98)
fig.tight_layout(rect=[0, 0, 1, 0.94])
utils.export_image_if_needed(props)
'''


def main() -> None:
    inputs = [
        "../results/small/*.vec",
        "../results/small/*.sca",
        "../results/large/*.vec",
        "../results/large/*.sca",
    ]
    charts = [
        Chart(
            type="MATPLOTLIB",
            template="generic_mpl",
            name="1) Packet Loss vs. Time (0-60s)",
            script=CHART1_SCRIPT,
            properties={"image_export_filename": "01_packet_loss_vs_time"},
        ),
        Chart(
            type="MATPLOTLIB",
            template="generic_mpl",
            name="2) End-to-End Delay vs. Time",
            script=CHART2_SCRIPT,
            properties={"image_export_filename": "02_end_to_end_delay_vs_time"},
        ),
        Chart(
            type="MATPLOTLIB",
            template="generic_mpl",
            name="3) OSPF vs. eBGP Convergence (Mean + Repeats)",
            script=CHART3_SCRIPT,
            properties={"image_export_filename": "03_ospf_vs_ebgp_convergence"},
        ),
        Chart(
            type="MATPLOTLIB",
            template="generic_mpl",
            name="4) Stall Duration & QoE Root Cause (Deney A/B)",
            script=CHART4_SCRIPT,
            properties={"image_export_filename": "04_stall_duration_comparison"},
        ),
        Chart(
            type="MATPLOTLIB",
            template="generic_mpl",
            name="5) Protocol Overhead vs. Time & Timer Sensitivity",
            script=CHART5_SCRIPT,
            properties={"image_export_filename": "05_protocol_overhead_vs_time"},
        ),
        Chart(
            type="MATPLOTLIB",
            template="generic_mpl",
            name="6) Real-Time Drift vs. Time (|t_wall - t_sim|)",
            script=CHART6_SCRIPT,
            properties={"image_export_filename": "06_realtime_drift_vs_time"},
        ),
    ]
    analysis = Analysis(inputs=inputs, items=charts)
    analysis.to_anf_file(str(ANF_PATH))
    print(f"OK: OMNeT++ Analysis dosyasi olusturuldu -> {ANF_PATH}")


if __name__ == "__main__":
    main()
