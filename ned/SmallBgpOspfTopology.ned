package ag_benzetimi;

import inet.common.scenario.ScenarioManager;
import inet.networklayer.configurator.ipv4.Ipv4NetworkConfigurator;
import inet.node.bgp.BgpRouter;
import inet.node.ethernet.Eth100M;
import inet.node.inet.StandardHost;
import inet.node.ospfv2.OspfRouter;

//
// Görev 3: Küçük Ölçekli Yedekli 2-AS Topolojisi (4 + 4 = 8 Yönlendirici)
//
// - AS 65001 (OSPF Area 0.0.0.0):
//     R1 (Giriş / Edge)
//     R2 (Üst Saf OSPF İç Omurga Router - Senaryo 4 Hedefi)
//     R3 (Üst Ana eBGP Sınır Router / Primary ASBR - Senaryo 5 Hedefi)
//     R4 (Alt Yedek eBGP Sınır Router / Backup ASBR)
//
// - AS 65002 (OSPF Area 0.0.0.0):
//     R5 (Üst Ana eBGP Sınır Router / Primary ASBR)
//     R6 (Alt Yedek eBGP Sınır Router / Backup ASBR)
//     R7 (Üst Saf OSPF İç Omurga Router)
//     R8 (Çıkış / Egress + Çıkış NAT Tablosu)
//
network SmallBgpOspfTopology
{
    parameters:
        @display("bgb=1100,460");
        @figure[as1Box](type=rectangle; pos=175,55; size=345,350; fillColor=#0ea5e9; fillOpacity=0.08; lineColor=#0284c7; lineWidth=2; lineStyle=dashed; cornerRadius=12);
        @figure[as1Label](type=text; pos=255,65; text="AS 65001 (OSPF Area 0)"; font=sans,12,bold; color=#0369a1);
        @figure[as2Box](type=rectangle; pos=580,55; size=345,350; fillColor=#a855f7; fillOpacity=0.08; lineColor=#7e22ce; lineWidth=2; lineStyle=dashed; cornerRadius=12);
        @figure[as2Label](type=text; pos=660,65; text="AS 65002 (OSPF Area 0)"; font=sans,12,bold; color=#6b21a8);
        @figure[ebgpLabel](type=text; pos=525,130; text="Çift eBGP"; font=sans,11,bold; color=#be123c);

    submodules:
        configurator: Ipv4NetworkConfigurator {
            parameters:
                @display("p=60,55;is=s");
        }
        scenarioManager: ScenarioManager {
            parameters:
                @display("p=60,115;is=s");
        }
        metricsRecorder: HybridMetricsRecorder {
            parameters:
                @display("p=60,175;is=s");
        }
        extVideoSource: StandardHost {
            parameters:
                @display("p=80,235;i=device/pc2");
        }

        // ================= AS 65001 (Sol Kurum) =================
        R1: OspfRouter {
            parameters:
                @display("p=220,235");
        }
        R2: OspfRouter {
            parameters:
                @display("p=340,140");
        }
        R3: BgpRouter {
            parameters:
                @display("p=465,140");
        }
        R4: BgpRouter {
            parameters:
                @display("p=465,330");
        }

        // ================= AS 65002 (Sağ Kurum) =================
        R5: BgpRouter {
            parameters:
                @display("p=635,140");
        }
        R6: BgpRouter {
            parameters:
                @display("p=635,330");
        }
        R7: OspfRouter {
            parameters:
                @display("p=760,140");
        }
        R8: OspfRouter {
            parameters:
                @display("p=880,235");
        }

        extVideoSink: StandardHost {
            parameters:
                @display("p=1020,235;i=device/pc2");
        }

    connections:
        // Dış Dünya Giriş Köprüsü (tapa -> R1)
        extVideoSource.ethg++ <--> Eth100M <--> R1.ethg++;

        // AS 65001 İç OSPF Bağlantıları
        R1.ethg++ <--> Eth100M <--> R2.ethg++;   // Üst Ana Yol 1 (Cost = 10)
        R2.ethg++ <--> Eth100M <--> R3.ethg++;   // Üst Ana Yol 2 (Cost = 10)
        R1.ethg++ <--> Eth100M <--> R4.ethg++;   // Alt Yedek Yol (Cost = 40)
        R3.ethg++ <--> Eth100M <--> R4.ethg++;   // Sınırlar Arası Dik Hat (Cost = 20)

        // AS 65001 <==> AS 65002 Dış eBGP Bağlantıları
        R3.ethg++ <--> Eth100M <--> R5.ethg++;   // Üst Birincil eBGP Hattı
        R4.ethg++ <--> Eth100M <--> R6.ethg++;   // Alt Yedek eBGP Hattı

        // AS 65002 İç OSPF Bağlantıları
        R5.ethg++ <--> Eth100M <--> R7.ethg++;   // Üst Ana Yol 1 (Cost = 10)
        R7.ethg++ <--> Eth100M <--> R8.ethg++;   // Üst Ana Yol 2 (Cost = 10)
        R6.ethg++ <--> Eth100M <--> R8.ethg++;   // Alt Yedek Yol (Cost = 40)
        R5.ethg++ <--> Eth100M <--> R6.ethg++;   // Sınırlar Arası Dik Hat (Cost = 20)

        // Dış Dünya Çıkış Köprüsü (R8 -> tapb / VLC)
        R8.ethg++ <--> Eth100M <--> extVideoSink.ethg++;
}
