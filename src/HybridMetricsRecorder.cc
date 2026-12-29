#include "HybridMetricsRecorder.h"

#include <algorithm>
#include <cmath>
#include <fstream>

#include "inet/common/ModuleAccess.h"
#include "inet/common/Simsignals.h"
#include "inet/linklayer/ethernet/base/EthernetMacBase.h"
#include "inet/linklayer/ethernet/common/Ethernet.h"
#include "inet/linklayer/ethernet/common/EthernetMacHeader_m.h"
#include "inet/networklayer/common/IpProtocolId_m.h"
#include "inet/networklayer/ipv4/Ipv4Header_m.h"
#include "inet/transportlayer/tcp_common/TcpHeader.h"
#include "inet/transportlayer/udp/UdpHeader_m.h"

namespace ag_benzetimi {

Define_Module(HybridMetricsRecorder);

inet::INetfilter::IHook::Result HybridMetricsRecorder::SilentIcmpDropHook::datagramLocalOutHook(inet::Packet *datagram)
{
    using namespace inet;
    const auto &ipHdr = datagram->peekAtFront<Ipv4Header>(b(-1), Chunk::PF_ALLOW_NULLPTR | Chunk::PF_ALLOW_INCOMPLETE);
    if (ipHdr && ipHdr->getProtocolId() == IP_PROT_ICMP)
        return DROP;
    return ACCEPT;
}

HybridMetricsRecorder::~HybridMetricsRecorder()
{
    cancelAndDelete(anchorStartMsg);
    cancelAndDelete(warmupDoneMsg);
    cancelAndDelete(driftTimerMsg);
    cancelAndDelete(windowTimerMsg);
}

void HybridMetricsRecorder::initialize(int stage)
{
    cSimpleModule::initialize(stage);

    if (stage == inet::INITSTAGE_LOCAL) {
        sourceHostPath = par("sourceHostPath").stdstringValue();
        sinkHostPath = par("sinkHostPath").stdstringValue();
        videoUdpPort = par("videoUdpPort").intValue();
        warmupEndTime = par("warmupEndTime");
        failureTime = par("failureTime");
        playoutBufferTargetMs = par("playoutBufferTargetMs").doubleValue();
        driftSampleInterval = par("driftSampleInterval");
        windowInterval = par("windowInterval");
        maxInFlightTimeout = par("maxInFlightTimeout");

        // Katman 1 Vektörleri (Simülasyon Motoru)
        realTimeDriftMsVec.setName("RealTimeDrift_ms");
        signedRealTimeLagMsVec.setName("SignedRealTimeLag_ms");
        simSpeedRatioVec.setName("SimSpeedRatio_simPerWall");

        // Katman 2 Vektörleri (Kontrol Düzlemi: OSPF & eBGP)
        protocolOverheadBytesPerSecVec.setName("ProtocolOverhead_BytesPerSec");
        ospfOverheadBytesPerSecVec.setName("OspfOverhead_BytesPerSec");
        bgpOverheadBytesPerSecVec.setName("BgpOverhead_BytesPerSec");
        protocolOverheadPktsPerSecVec.setName("ProtocolOverhead_PktsPerSec");
        fibConvergenceEventMsVec.setName("FibConvergenceEvents_ms");

        // Katman 3 Vektörleri (Veri Düzlemi / QoS)
        packetLossRatePercentVec.setName("PacketLossRate_Percent");
        lostPacketsPerSecVec.setName("LostVideoPackets_PerSec");
        endToEndDelayMsVec.setName("EndToEndDelay_ms");
        jitterMsVec.setName("Jitter_RFC3550_ms");
        videoThroughputKbpsVec.setName("VideoThroughput_kbps");

        // Katman 4 Vektörleri (Uygulama / VLC QoE)
        playoutBufferMsVec.setName("PlayoutBufferLevel_ms");
        stallActiveVec.setName("VideoStallActive");

        anchorStartMsg = new omnetpp::cMessage("anchorWallClockStart");
        warmupDoneMsg = new omnetpp::cMessage("triggerExternalVideoStart");
        driftTimerMsg = new omnetpp::cMessage("driftAndBufferSampleTimer");
        windowTimerMsg = new omnetpp::cMessage("periodicWindowFlushTimer");
    }
    else if (stage == inet::INITSTAGE_LAST) {
        omnetpp::cModule *srcHost = findModuleByPath(sourceHostPath.c_str());
        omnetpp::cModule *snkHost = findModuleByPath(sinkHostPath.c_str());
        if (!srcHost || !snkHost) {
            throw omnetpp::cRuntimeError("HybridMetricsRecorder: sourceHostPath ('%s') veya sinkHostPath ('%s') bulunamadi!",
                                         sourceHostPath.c_str(), sinkHostPath.c_str());
        }

        // Canlı TAP arayüzü varsa 'eth[0].tap', sentetik test modundaysa 'eth[0].mac' dinlenir
        omnetpp::cModule *srcEth = srcHost->getSubmodule("eth", 0);
        if (!srcEth)
            throw omnetpp::cRuntimeError("HybridMetricsRecorder: sourceHost üzerinde eth[0] bulunamadi!");
        sourceTapOrMac = srcEth->getSubmodule("tap");
        if (!sourceTapOrMac)
            sourceTapOrMac = srcEth->getSubmodule("mac");

        omnetpp::cModule *snkEth = snkHost->getSubmodule("eth", 0);
        if (!snkEth)
            throw omnetpp::cRuntimeError("HybridMetricsRecorder: sinkHost üzerinde eth[0] bulunamadi!");
        sinkMac = snkEth->getSubmodule("mac");

        if (!sourceTapOrMac || !sinkMac)
            throw omnetpp::cRuntimeError("HybridMetricsRecorder: giris veya cikis alt modulleri bulunamadi!");

        sigPacketSentToLower = inet::packetSentToLowerSignal;
        sigRxPkOk = registerSignal("rxPkOk");
        sigRouteAdded = inet::routeAddedSignal;
        sigRouteDeleted = inet::routeDeletedSignal;
        sigRouteChanged = inet::routeChangedSignal;

        omnetpp::cModule *sys = getSimulation()->getSystemModule();
        sys->subscribe(sigPacketSentToLower, this);
        sys->subscribe(sigRxPkOk, this);
        sys->subscribe(sigRouteAdded, this);
        sys->subscribe(sigRouteDeleted, this);
        sys->subscribe(sigRouteChanged, this);

        // Yönlendiricilerin arıza anında ağa gereksiz ICMP hata paketi basmasını kapat
        for (omnetpp::cModule::SubmoduleIterator it(sys); !it.end(); ++it) {
            omnetpp::cModule *sub = *it;
            if (sub == srcHost || sub == snkHost)
                continue;
            if (auto *nf = dynamic_cast<inet::INetfilter *>(sub->findModuleByPath(".ipv4.ip"))) {
                nf->registerHook(0, &icmpDropHook);
            }
        }

        // t = 0.0 anında ilk olay işlendiğinde duvar saatini kilitle (Qtenv bekleme süresini dışlamak için)
        scheduleAt(omnetpp::simTime(), anchorStartMsg);
        scheduleAt(warmupEndTime, warmupDoneMsg);
        scheduleAt(omnetpp::simTime() + driftSampleInterval, driftTimerMsg);
        scheduleAt(omnetpp::simTime() + windowInterval, windowTimerMsg);
    }
}

void HybridMetricsRecorder::handleMessage(omnetpp::cMessage *msg)
{
    if (msg == anchorStartMsg) {
        wallClockStart = std::chrono::steady_clock::now();
        prevTickWallTime = wallClockStart;
        prevTickSimTime = omnetpp::simTime();
        wallClockAnchored = true;
    }
    else if (msg == warmupDoneMsg) {
        // Simülasyon saati tam t = 5.0 sn'ye ulaştığında dış dünyadaki FFmpeg canlı yayınını tetikle!
        std::ofstream flagFile("/tmp/omnet_video_start.flag");
        flagFile << "1\n";
        flagFile.close();
    }
    else if (msg == driftTimerMsg) {
        sampleDriftAndPlayoutBuffer();
        scheduleAt(omnetpp::simTime() + driftSampleInterval, driftTimerMsg);
    }
    else if (msg == windowTimerMsg) {
        flushPeriodicWindow();
        scheduleAt(omnetpp::simTime() + windowInterval, windowTimerMsg);
    }
}

bool HybridMetricsRecorder::extractVideoHash(const inet::Packet *packet, uint64_t &outHash, int64_t &outFrameBytes) const
{
    using namespace inet;
    const auto &ethHdr = packet->peekAtFront<EthernetMacHeader>(b(-1), Chunk::PF_ALLOW_NULLPTR | Chunk::PF_ALLOW_INCOMPLETE);
    if (!ethHdr || ethHdr->getTypeOrLength() != ETHERTYPE_IPv4)
        return false;

    b ipOffset = ethHdr->getChunkLength();
    if (ipOffset >= packet->getTotalLength())
        return false;

    const auto &ipHdr = packet->peekDataAt<Ipv4Header>(ipOffset, b(-1), Chunk::PF_ALLOW_NULLPTR | Chunk::PF_ALLOW_INCOMPLETE);
    if (!ipHdr || ipHdr->getProtocolId() != IP_PROT_UDP)
        return false;

    b udpOffset = ipOffset + ipHdr->getChunkLength();
    if (udpOffset >= packet->getTotalLength())
        return false;

    const auto &udpHdr = packet->peekDataAt<UdpHeader>(udpOffset, b(-1), Chunk::PF_ALLOW_NULLPTR | Chunk::PF_ALLOW_INCOMPLETE);
    if (!udpHdr || static_cast<int>(udpHdr->getDestPort()) != videoUdpPort)
        return false;

    // OMNeT++ treeId paket simülasyona girdiği andan (tapa) çıktığı ana (tapb) kadar NAT değişse bile sabit ve benzersizdir (O(1))
    outHash = static_cast<uint64_t>(packet->getTreeId());
    outFrameBytes = packet->getByteLength();
    return true;
}

void HybridMetricsRecorder::inspectRouterControlPacket(const inet::Packet *packet)
{
    using namespace inet;
    const auto &ethHdr = packet->peekAtFront<EthernetMacHeader>(b(-1), Chunk::PF_ALLOW_NULLPTR | Chunk::PF_ALLOW_INCOMPLETE);
    if (!ethHdr || ethHdr->getTypeOrLength() != ETHERTYPE_IPv4)
        return;

    b ipOffset = ethHdr->getChunkLength();
    if (ipOffset >= packet->getTotalLength())
        return;

    const auto &ipHdr = packet->peekDataAt<Ipv4Header>(ipOffset, b(-1), Chunk::PF_ALLOW_NULLPTR | Chunk::PF_ALLOW_INCOMPLETE);
    if (!ipHdr)
        return;

    const uint64_t frameBytes = static_cast<uint64_t>(packet->getByteLength());
    const IpProtocolId proto = ipHdr->getProtocolId();

    // 1) OSPF Kontrol Paketi (IPv4 Protocol 89: Hello, DD, LSR, LSU/LSA, LSAck)
    if (proto == IP_PROT_OSPF) {
        totalOspfPkts++;
        totalOspfBytes += frameBytes;
        windowOspfPkts++;
        windowOspfBytes += frameBytes;
    }
    // 2) eBGP Kontrol Paketi (TCP Port 179: OPEN, UPDATE, KEEPALIVE, NOTIFICATION + BGP TCP ACK/SYN)
    else if (proto == IP_PROT_TCP) {
        b tcpOffset = ipOffset + ipHdr->getChunkLength();
        if (tcpOffset >= packet->getTotalLength())
            return;
        const auto &tcpHdr = packet->peekDataAt<tcp::TcpHeader>(tcpOffset, b(-1), Chunk::PF_ALLOW_NULLPTR | Chunk::PF_ALLOW_INCOMPLETE);
        if (tcpHdr && (tcpHdr->getSrcPort() == 179 || tcpHdr->getDestPort() == 179)) {
            totalBgpPkts++;
            totalBgpBytes += frameBytes;
            windowBgpPkts++;
            windowBgpBytes += frameBytes;
        }
    }
}

void HybridMetricsRecorder::handleIngressVideoPacket(const inet::Packet *packet)
{
    if (omnetpp::simTime() < warmupEndTime)
        return;

    uint64_t pktKey = 0;
    int64_t frameBytes = 0;
    if (!extractVideoHash(packet, pktKey, frameBytes))
        return;

    totalVideoTxPkts++;
    inFlightVideoPkts[pktKey].push_back(InFlightPacketInfo{omnetpp::simTime(), nextVideoSeqNo++});
}

void HybridMetricsRecorder::handleEgressVideoPacket(const inet::Packet *packet)
{
    if (omnetpp::simTime() < warmupEndTime)
        return;

    uint64_t pktKey = 0;
    int64_t frameBytes = 0;
    if (!extractVideoHash(packet, pktKey, frameBytes))
        return;

    const omnetpp::simtime_t now = omnetpp::simTime();

    // Önce zaman aşımına uğramış (yolda düşmüş) eski paketleri tespit et
    expireLostInFlightPackets(now);

    auto it = inFlightVideoPkts.find(pktKey);
    if (it == inFlightVideoPkts.end() || it->second.empty())
        return;

    InFlightPacketInfo info = it->second.front();
    it->second.pop_front();
    if (it->second.empty())
        inFlightVideoPkts.erase(it);

    totalVideoRxPkts++;
    windowVideoRxPkts++;
    windowVideoRxBytes += static_cast<uint64_t>(frameBytes);
    rxPktsSinceLastTick++;
    lastVideoRxSimTime = now;

    // İlk video paketi ulaştığında VLC tamponunu başlangıç doluluğuna (400 ms) kur
    if (!playbackStarted) {
        playbackStarted = true;
        isStalled = false;
        playoutBufferSec = playoutBufferTargetMs / 1000.0;
    }

    // Arıza sonrası kayıp yaşandıysa ve yedek yoldan ilk sağlıklı paket ulaştıysa kaydet
    if (failureTime >= 0 && now >= failureTime && hadPostFailureLoss && firstRecoveredVideoRxTime < 0) {
        if (info.txTime > lastPostFailureLossTxTime) {
            firstRecoveredVideoRxTime = now;
        }
    }

    // Katman 3: Uçtan Uca Gecikme (End-to-End Delay) ve RFC 3550 Jitter
    const double delayMs = (now - info.txTime).dbl() * 1000.0;
    endToEndDelayMsVec.recordWithTimestamp(now, delayMs);
    sumDelayMs += delayMs;
    if (delayMs > maxDelayMs)
        maxDelayMs = delayMs;

    if (hasPrevDelay) {
        const double diffMs = std::abs(delayMs - prevDelayMs);
        rfc3550JitterMs += (diffMs - rfc3550JitterMs) / 16.0;
        jitterMsVec.recordWithTimestamp(now, rfc3550JitterMs);
        sumJitterMs += rfc3550JitterMs;
        if (rfc3550JitterMs > maxJitterMs)
            maxJitterMs = rfc3550JitterMs;
    }
    else {
        hasPrevDelay = true;
        jitterMsVec.recordWithTimestamp(now, 0.0);
    }
    prevDelayMs = delayMs;
}

void HybridMetricsRecorder::expireLostInFlightPackets(omnetpp::simtime_t now)
{
    const omnetpp::simtime_t cutoff = now - maxInFlightTimeout;
    for (auto it = inFlightVideoPkts.begin(); it != inFlightVideoPkts.end(); ) {
        auto &q = it->second;
        while (!q.empty() && q.front().txTime <= cutoff) {
            const omnetpp::simtime_t lostTxTime = q.front().txTime;
            q.pop_front();
            totalVideoLostPkts++;
            windowVideoLostPkts++;

            if (failureTime >= 0 && lostTxTime >= failureTime) {
                if (!hadPostFailureLoss) {
                    hadPostFailureLoss = true;
                    firstPostFailureLossTime = lostTxTime;
                }
                if (lostTxTime > lastPostFailureLossTxTime)
                    lastPostFailureLossTxTime = lostTxTime;
                // Yeni bir kayıp olduysa daha önceki geçici kurtulma işaretini sıfırla
                firstRecoveredVideoRxTime = -1;
            }
        }
        if (q.empty())
            it = inFlightVideoPkts.erase(it);
        else
            ++it;
    }
}

void HybridMetricsRecorder::sampleDriftAndPlayoutBuffer()
{
    const auto nowWall = std::chrono::steady_clock::now();
    const omnetpp::simtime_t nowSim = omnetpp::simTime();

    if (!wallClockAnchored) {
        wallClockStart = nowWall;
        prevTickWallTime = nowWall;
        prevTickSimTime = nowSim;
        wallClockAnchored = true;
    }

    const double wallElapsedSec = std::chrono::duration<double>(nowWall - wallClockStart).count();
    const double simElapsedSec = nowSim.dbl();
    const double signedLagMs = (wallElapsedSec - simElapsedSec) * 1000.0;
    const double absDriftMs = std::abs(signedLagMs);

    const double deltaWallSec = std::max(1e-6, std::chrono::duration<double>(nowWall - prevTickWallTime).count());
    const double deltaSimSec = (nowSim - prevTickSimTime).dbl();
    const double speedRatio = deltaSimSec / deltaWallSec;

    realTimeDriftMsVec.record(absDriftMs);
    signedRealTimeLagMsVec.record(signedLagMs);
    simSpeedRatioVec.record(speedRatio);

    sumAbsDriftMs += absDriftMs;
    if (absDriftMs > maxAbsDriftMs)
        maxAbsDriftMs = absDriftMs;
    driftSampleCount++;

    // --- Katman 4: VLC Playout Buffer (400 ms) Durum Makinesi ---
    const double targetBufSec = playoutBufferTargetMs / 1000.0;
    if (playbackStarted) {
        const bool networkDelivering = (rxPktsSinceLastTick > 0) ||
                                       (lastVideoRxSimTime >= 0 && (nowSim - lastVideoRxSimTime).dbl() <= 0.12);
        const double mediaAddedSec = networkDelivering ? deltaSimSec : 0.0;

        if (!isStalled) {
            // Oynatım aktifken gerçek VLC duvar saati hızında (deltaWallSec) tampon tüketir
            playoutBufferSec = std::min(targetBufSec, playoutBufferSec + mediaAddedSec - deltaWallSec);
            if (playoutBufferSec <= 0.0) {
                playoutBufferSec = 0.0;
                isStalled = true;
                interruptionCount++;
            }
        }
        else {
            // Donma (Stall) süresince görüntü durur; paket geliyorsa tampon 400 ms'ye kadar yeniden dolar
            totalStallDurationSec += deltaWallSec;
            if (!networkDelivering)
                networkInducedStallSec += deltaWallSec;
            else if (speedRatio < 0.90)
                driftInducedStallSec += deltaWallSec;
            else
                networkInducedStallSec += deltaWallSec; // Ağ kesintisi sonrası 400 ms yeniden tamponlama (rebuffering)

            playoutBufferSec += mediaAddedSec;
            if (playoutBufferSec >= targetBufSec) {
                playoutBufferSec = targetBufSec;
                isStalled = false;
            }
        }
    }

    playoutBufferMsVec.record(playoutBufferSec * 1000.0);
    stallActiveVec.record(isStalled ? 1.0 : 0.0);


    rxPktsSinceLastTick = 0;
    prevTickWallTime = nowWall;
    prevTickSimTime = nowSim;
}

void HybridMetricsRecorder::flushPeriodicWindow()
{
    const omnetpp::simtime_t now = omnetpp::simTime();
    expireLostInFlightPackets(now);

    const double winSec = windowInterval.dbl();

    // Katman 2: Saniyelik Kontrol Yükü (Overhead)
    const double ospfBps = static_cast<double>(windowOspfBytes) / winSec;
    const double bgpBps = static_cast<double>(windowBgpBytes) / winSec;
    const double totalCtrlBps = ospfBps + bgpBps;
    const double totalCtrlPps = static_cast<double>(windowOspfPkts + windowBgpPkts) / winSec;

    ospfOverheadBytesPerSecVec.record(ospfBps);
    bgpOverheadBytesPerSecVec.record(bgpBps);
    protocolOverheadBytesPerSecVec.record(totalCtrlBps);
    protocolOverheadPktsPerSecVec.record(totalCtrlPps);

    windowOspfBytes = 0;
    windowOspfPkts = 0;
    windowBgpBytes = 0;
    windowBgpPkts = 0;

    // Katman 3: Saniyelik Paket Kayıp Oranı ve Video Bit Hızı (Warm-up sonrasında)
    if (now >= warmupEndTime) {
        const uint64_t winTotal = windowVideoRxPkts + windowVideoLostPkts;
        const double lossPct = (winTotal > 0)
                                   ? (100.0 * static_cast<double>(windowVideoLostPkts) / static_cast<double>(winTotal))
                                   : 0.0;
        const double lostPerSec = static_cast<double>(windowVideoLostPkts) / winSec;
        const double throughputKbps = (static_cast<double>(windowVideoRxBytes) * 8.0) / (winSec * 1000.0);

        packetLossRatePercentVec.record(lossPct);
        lostPacketsPerSecVec.record(lostPerSec);
        videoThroughputKbpsVec.record(throughputKbps);
    }

    windowVideoRxPkts = 0;
    windowVideoRxBytes = 0;
    windowVideoLostPkts = 0;
}

void HybridMetricsRecorder::receiveSignal(omnetpp::cComponent *source, omnetpp::simsignal_t signalID,
                                         omnetpp::cObject *obj, omnetpp::cObject *details)
{
    Enter_Method_Silent();

    if (signalID == sigRouteAdded || signalID == sigRouteDeleted || signalID == sigRouteChanged) {
        const omnetpp::simtime_t now = omnetpp::simTime();
        if (failureTime >= 0 && now >= failureTime) {
            fibUpdatesAfterFailure++;
            if (firstFibChangeAfterFailure < 0)
                firstFibChangeAfterFailure = now;
            lastFibChangeAfterFailure = now;
            fibConvergenceEventMsVec.recordWithTimestamp(now, (now - failureTime).dbl() * 1000.0);
        }
        return;
    }

    auto *pkt = dynamic_cast<const inet::Packet *>(obj);
    if (!pkt)
        return;

    auto *srcMod = dynamic_cast<omnetpp::cModule *>(source);
    if (!srcMod)
        return;

    if (signalID == sigPacketSentToLower) {
        if (srcMod == sourceTapOrMac) {
            handleIngressVideoPacket(pkt);
            return;
        }

        // Yalnızca yönlendiricilerin fiziksel Ethernet MAC katmanlarından hatta çıkan kontrol paketlerini say
        if (dynamic_cast<inet::EthernetMacBase *>(srcMod) != nullptr) {
            omnetpp::cModule *node = inet::findContainingNode(srcMod);
            omnetpp::cModule *srcNode = inet::findContainingNode(sourceTapOrMac);
            omnetpp::cModule *snkNode = inet::findContainingNode(sinkMac);
            if (node && node != srcNode && node != snkNode) {
                inspectRouterControlPacket(pkt);
            }
        }
    }
    else if (signalID == sigRxPkOk) {
        if (srcMod == sinkMac) {
            handleEgressVideoPacket(pkt);
        }
    }
}

void HybridMetricsRecorder::finish()
{
    expireLostInFlightPackets(omnetpp::simTime());

    // --- 1. KATMAN SKALERLERİ: Simülasyon Motoru (Real-Time Drift) ---
    const double meanDriftMs = (driftSampleCount > 0) ? (sumAbsDriftMs / static_cast<double>(driftSampleCount)) : 0.0;
    recordScalar("L1_MeanRealTimeDrift_ms", meanDriftMs);
    recordScalar("L1_MaxRealTimeDrift_ms", maxAbsDriftMs);

    // --- 2. KATMAN SKALERLERİ: Kontrol Düzlemi (Overhead & Convergence) ---
    recordScalar("L2_TotalOspfOverhead_Pkts", static_cast<double>(totalOspfPkts));
    recordScalar("L2_TotalOspfOverhead_Bytes", static_cast<double>(totalOspfBytes));
    recordScalar("L2_TotalBgpOverhead_Pkts", static_cast<double>(totalBgpPkts));
    recordScalar("L2_TotalBgpOverhead_Bytes", static_cast<double>(totalBgpBytes));
    recordScalar("L2_TotalProtocolOverhead_Pkts", static_cast<double>(totalOspfPkts + totalBgpPkts));
    recordScalar("L2_TotalProtocolOverhead_Bytes", static_cast<double>(totalOspfBytes + totalBgpBytes));

    double fibConvergenceSec = 0.0;
    double dataRecoverySec = 0.0;
    if (failureTime >= 0) {
        if (lastFibChangeAfterFailure >= failureTime)
            fibConvergenceSec = (lastFibChangeAfterFailure - failureTime).dbl();
        if (hadPostFailureLoss && firstRecoveredVideoRxTime >= failureTime)
            dataRecoverySec = (firstRecoveredVideoRxTime - failureTime).dbl();
        else
            dataRecoverySec = fibConvergenceSec;
    }
    recordScalar("L2_RouteConvergenceTime_sec", fibConvergenceSec);
    recordScalar("L2_VideoFlowRecoveryTime_sec", dataRecoverySec);
    recordScalar("L2_FibUpdatesAfterFailure_count", static_cast<double>(fibUpdatesAfterFailure));

    // --- 3. KATMAN SKALERLERİ: Veri Düzlemi / QoS ---
    const uint64_t resolvedVideoPkts = totalVideoRxPkts + totalVideoLostPkts;
    const double overallLossPct = (resolvedVideoPkts > 0)
                                      ? (100.0 * static_cast<double>(totalVideoLostPkts) / static_cast<double>(resolvedVideoPkts))
                                      : 0.0;
    const double meanDelayMs = (totalVideoRxPkts > 0) ? (sumDelayMs / static_cast<double>(totalVideoRxPkts)) : 0.0;
    const double meanJitterMs = (totalVideoRxPkts > 1) ? (sumJitterMs / static_cast<double>(totalVideoRxPkts - 1)) : 0.0;

    recordScalar("L3_VideoPacketsSent_count", static_cast<double>(totalVideoTxPkts));
    recordScalar("L3_VideoPacketsDelivered_count", static_cast<double>(totalVideoRxPkts));
    recordScalar("L3_VideoPacketsLost_count", static_cast<double>(totalVideoLostPkts));
    recordScalar("L3_PacketLossRate_Percent", overallLossPct);
    recordScalar("L3_MeanEndToEndDelay_ms", meanDelayMs);
    recordScalar("L3_MaxEndToEndDelay_ms", maxDelayMs);
    recordScalar("L3_MeanJitter_RFC3550_ms", meanJitterMs);
    recordScalar("L3_MaxJitter_RFC3550_ms", maxJitterMs);

    // --- 4. KATMAN SKALERLERİ: Uygulama / VLC QoE ---
    recordScalar("L4_StallDuration_sec", totalStallDurationSec);
    recordScalar("L4_InterruptionCount", static_cast<double>(interruptionCount));
    recordScalar("L4_NetworkInducedStall_sec", networkInducedStallSec);
    recordScalar("L4_DriftInducedStall_sec", driftInducedStallSec);
}

} // namespace ag_benzetimi
