package ag_benzetimi;

import inet.common.scenario.ScenarioManager;
import inet.networklayer.configurator.ipv4.Ipv4NetworkConfigurator;
import inet.node.bgp.BgpRouter;
import inet.node.ethernet.Eth100M;
import inet.node.inet.StandardHost;
import inet.node.ospfv2.OspfRouter;

//
// Görev 6: Büyük Ölçekli Çok Katmanlı 2-AS ISP Omurga Topolojisi (10 + 10 = 20 Yönlendirici)
//
// - AS 65001 (10 Yönlendirici, OSPF Area 0.0.0.0):
//     L1          : Giriş Kenar Yönlendiricisi (Edge / tapa)
//     L2, L3      : Üst Birincil Ekspres Omurga (Cost: 5+5+5 = 15, L2 -> Senaryo 4 Hedefi)
//     L4..L7      : Orta Bölgesel Dağıtım Zinciri (Yedek çok atlamalı yol, Cost: 15+10+8+8+8 = 49)
//     L8          : Güney Metro Halkası Yönlendiricisi
//     L9          : Üst Ana eBGP Sınır Yönlendiricisi / Primary ASBR (Senaryo 5 Hedefi)
//     L10         : Alt Yedek eBGP Sınır Yönlendiricisi / Backup ASBR
//
// - AS 65002 (10 Yönlendirici, OSPF Area 0.0.0.0):
//     L11         : Üst Ana eBGP Sınır Yönlendiricisi / Primary ASBR
//     L12         : Alt Yedek eBGP Sınır Yönlendiricisi / Backup ASBR
//     L13, L14    : Üst Birincil Ekspres Omurga (Cost: 5+5+5 = 15)
//     L15..L18    : Orta Bölgesel Dağıtım Zinciri (Yedek çok atlamalı yol)
//     L19         : Güney Metro Halkası Yönlendiricisi
//     L20         : Çıkış Kenar Yönlendiricisi (Egress + Çıkış NAT Tablosu -> tapb / VLC)
//
network LargeBgpOspfTopology
{
    parameters:
        @display("bgb=1460,620");
        @figure[as1Box](type=rectangle; pos=165,45; size=520,530; fillColor=#0ea5e9; fillOpacity=0.08; lineColor=#0284c7; lineWidth=2; lineStyle=dashed; cornerRadius=12);
        @figure[as1Label](type=text; pos=315,55; text="AS 65001 (10 Router - OSPF Area 0)"; font=sans,12,bold; color=#0369a1);
        @figure[as2Box](type=rectangle; pos=775,45; size=520,530; fillColor=#a855f7; fillOpacity=0.08; lineColor=#7e22ce; lineWidth=2; lineStyle=dashed; cornerRadius=12);
        @figure[as2Label](type=text; pos=925,55; text="AS 65002 (10 Router - OSPF Area 0)"; font=sans,12,bold; color=#6b21a8);
        @figure[ebgpLabel](type=text; pos=702,135; text="Çift eBGP"; font=sans,11,bold; color=#be123c);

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
                @display("p=75,300;i=device/pc2");
        }

        // ================= AS 65001 (Sol Kurum: L1 .. L10) =================
        L1: OspfRouter {
            parameters:
                @display("p=205,300");
        }
        L2: OspfRouter {
            parameters:
                @display("p=330,150");
        }
        L3: OspfRouter {
            parameters:
                @display("p=485,150");
        }
        L4: OspfRouter {
            parameters:
                @display("p=290,320");
        }
        L5: OspfRouter {
            parameters:
                @display("p=385,320");
        }
        L6: OspfRouter {
            parameters:
                @display("p=480,320");
        }
        L7: OspfRouter {
            parameters:
                @display("p=565,320");
        }
        L8: OspfRouter {
            parameters:
                @display("p=430,485");
        }
        L9: BgpRouter {
            parameters:
                @display("p=635,150");
        }
        L10: BgpRouter {
            parameters:
                @display("p=635,460");
        }

        // ================= AS 65002 (Sağ Kurum: L11 .. L20) =================
        L11: BgpRouter {
            parameters:
                @display("p=825,150");
        }
        L12: BgpRouter {
            parameters:
                @display("p=825,460");
        }
        L13: OspfRouter {
            parameters:
                @display("p=975,150");
        }
        L14: OspfRouter {
            parameters:
                @display("p=1130,150");
        }
        L15: OspfRouter {
            parameters:
                @display("p=895,320");
        }
        L16: OspfRouter {
            parameters:
                @display("p=980,320");
        }
        L17: OspfRouter {
            parameters:
                @display("p=1075,320");
        }
        L18: OspfRouter {
            parameters:
                @display("p=1170,320");
        }
        L19: OspfRouter {
            parameters:
                @display("p=1030,485");
        }
        L20: OspfRouter {
            parameters:
                @display("p=1255,300");
        }

        extVideoSink: StandardHost {
            parameters:
                @display("p=1385,300;i=device/pc2");
        }

    connections:
        // Dış Dünya Giriş Köprüsü (tapa -> L1)
        extVideoSource.ethg++ <--> Eth100M <--> L1.ethg++;

        // AS 65001 İç OSPF Bağlantıları (15 Hat)
        L1.ethg++ <--> Eth100M <--> L2.ethg++;
        L2.ethg++ <--> Eth100M <--> L3.ethg++;
        L3.ethg++ <--> Eth100M <--> L9.ethg++;

        L1.ethg++ <--> Eth100M <--> L4.ethg++;
        L4.ethg++ <--> Eth100M <--> L5.ethg++;
        L5.ethg++ <--> Eth100M <--> L6.ethg++;
        L6.ethg++ <--> Eth100M <--> L7.ethg++;
        L7.ethg++ <--> Eth100M <--> L9.ethg++;
        L7.ethg++ <--> Eth100M <--> L10.ethg++;

        L4.ethg++ <--> Eth100M <--> L8.ethg++;
        L8.ethg++ <--> Eth100M <--> L7.ethg++;
        L8.ethg++ <--> Eth100M <--> L10.ethg++;

        L2.ethg++ <--> Eth100M <--> L4.ethg++;
        L3.ethg++ <--> Eth100M <--> L6.ethg++;
        L9.ethg++ <--> Eth100M <--> L10.ethg++;

        // AS 65001 <==> AS 65002 Kurumlar Arası Dış eBGP Bağlantıları (2 Hat)
        L9.ethg++ <--> Eth100M <--> L11.ethg++;
        L10.ethg++ <--> Eth100M <--> L12.ethg++;

        // AS 65002 İç OSPF Bağlantıları (15 Hat)
        L11.ethg++ <--> Eth100M <--> L13.ethg++;
        L13.ethg++ <--> Eth100M <--> L14.ethg++;
        L14.ethg++ <--> Eth100M <--> L20.ethg++;

        L18.ethg++ <--> Eth100M <--> L20.ethg++;
        L17.ethg++ <--> Eth100M <--> L18.ethg++;
        L16.ethg++ <--> Eth100M <--> L17.ethg++;
        L15.ethg++ <--> Eth100M <--> L16.ethg++;
        L11.ethg++ <--> Eth100M <--> L15.ethg++;
        L12.ethg++ <--> Eth100M <--> L15.ethg++;

        L19.ethg++ <--> Eth100M <--> L18.ethg++;
        L15.ethg++ <--> Eth100M <--> L19.ethg++;
        L12.ethg++ <--> Eth100M <--> L19.ethg++;

        L14.ethg++ <--> Eth100M <--> L18.ethg++;
        L13.ethg++ <--> Eth100M <--> L16.ethg++;
        L11.ethg++ <--> Eth100M <--> L12.ethg++;

        // Dış Dünya Çıkış Köprüsü (L20 -> tapb / VLC)
        L20.ethg++ <--> Eth100M <--> extVideoSink.ethg++;
}
