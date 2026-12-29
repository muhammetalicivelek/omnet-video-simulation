package ag_benzetimi;

import inet.networklayer.configurator.ipv4.Ipv4NetworkConfigurator;
import inet.node.ethernet.Eth100M;
import inet.node.inet.Router;
import inet.node.inet.StandardHost;

//
// Görev 2: Tek Yönlendiricili Canlı Hibrit Video Köprüsü ("Hello World" Emülasyon Testi)
//
// Veri Akış Yolu:
//   [Gerçek FFmpeg] --> Linux 'tapa' (10.10.1.1)
//                   --> extVideoSource (ExtUpperEthernetInterface)
//                   --> router (eth0: 10.10.1.2 <--> eth1: 10.20.1.2)
//                   --> extVideoSink (ExtUpperEthernetInterface)
//                   --> Linux 'tapb' (10.20.1.1) --> [Gerçek VLC Media Player]
//
network SingleRouterBridge
{
    parameters:
        @display("bgb=800,320");
    submodules:
        configurator: Ipv4NetworkConfigurator {
            parameters:
                @display("p=80,60;is=s");
        }
        extVideoSource: StandardHost {
            parameters:
                @display("p=150,180;i=device/pc2");
        }
        router: Router {
            parameters:
                @display("p=400,180");
        }
        extVideoSink: StandardHost {
            parameters:
                @display("p=650,180;i=device/pc2");
        }
    connections:
        extVideoSource.ethg++ <--> Eth100M <--> router.ethg++;
        router.ethg++ <--> Eth100M <--> extVideoSink.ethg++;
}
