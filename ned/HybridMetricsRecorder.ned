package ag_benzetimi;

//
// Görev 4: 4 Katmanlı (8 Zorunlu Metrik) Doğrudan OMNeT++ (.vec / .sca) Ölçüm Modülü
//
// Katman 1 (Simülasyon Motoru):
//   - Real-Time Drift (|t_wall - t_sim|) [ms] ve Hız Oranı (simsec/wallsec)
// Katman 2 (Kontrol Düzlemi - OSPF & eBGP):
//   - Protocol Overhead (OSPF IP Proto 89 + BGP TCP Port 179 paket/bayt yükü)
//   - Route Convergence Time (t_stable - t_failure) [sn]
// Katman 3 (Veri Düzlemi - Ağ Kalitesi / QoS):
//   - Packet Loss Rate [%], End-to-End Delay [ms], Jitter (RFC 3550) [ms]
// Katman 4 (Uygulama / Kullanıcı Deneyimi - VLC QoE):
//   - Playout Buffer Seviyesi [ms], Stall Duration [sn], Interruption Count [adet]
//
simple HybridMetricsRecorder
{
    parameters:
        @class(ag_benzetimi::HybridMetricsRecorder);
        @display("i=block/chart");

        string sourceHostPath = default("^.extVideoSource");
        string sinkHostPath = default("^.extVideoSink");
        int videoUdpPort = default(5004);

        double warmupEndTime @unit(s) = default(5s);
        double failureTime @unit(s) = default(-1s);        // Arızasız senaryolarda -1s, arızalı senaryolarda 20s
        double playoutBufferTargetMs = default(400.0);     // VLC --network-caching=400 (400 ms)
        double driftSampleInterval @unit(s) = default(0.1s);
        double windowInterval @unit(s) = default(0.5s);
        double maxInFlightTimeout @unit(s) = default(0.05s);
}
