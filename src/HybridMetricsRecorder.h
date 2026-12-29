#ifndef AG_BENZETIMI_HYBRIDMETRICSRECORDER_H
#define AG_BENZETIMI_HYBRIDMETRICSRECORDER_H

#include <chrono>
#include <cstdint>
#include <deque>
#include <string>
#include <unordered_map>

#include <omnetpp.h>
#include "inet/common/INETDefs.h"
#include "inet/common/packet/Packet.h"
#include "inet/networklayer/contract/INetfilter.h"

namespace ag_benzetimi {

class HybridMetricsRecorder : public omnetpp::cSimpleModule, public omnetpp::cListener
{
  private:
    struct InFlightPacketInfo {
        omnetpp::simtime_t txTime;
        uint64_t seqNo = 0;
    };

    // Arıza/blackhole anında yönlendiricilerin geriye gereksiz ICMP hata paketi basmasını engeller
    class SilentIcmpDropHook : public inet::NetfilterBase::HookBase
    {
      public:
        virtual ~SilentIcmpDropHook() override {
            while (!netfilters.empty())
                netfilters.back()->unregisterHook(this);
        }
        virtual Result datagramPreRoutingHook(inet::Packet *) override { return ACCEPT; }
        virtual Result datagramForwardHook(inet::Packet *) override { return ACCEPT; }
        virtual Result datagramPostRoutingHook(inet::Packet *) override { return ACCEPT; }
        virtual Result datagramLocalInHook(inet::Packet *) override { return ACCEPT; }
        virtual Result datagramLocalOutHook(inet::Packet *datagram) override;
    };

    SilentIcmpDropHook icmpDropHook;

    // --- Yapılandırma Parametreleri ---
    std::string sourceHostPath;
    std::string sinkHostPath;
    int videoUdpPort = 5004;
    omnetpp::simtime_t warmupEndTime;
    omnetpp::simtime_t failureTime;
    double playoutBufferTargetMs = 400.0;
    omnetpp::simtime_t driftSampleInterval;
    omnetpp::simtime_t windowInterval;
    omnetpp::simtime_t maxInFlightTimeout;

    // --- Modül Kimlikleri ve Sinyaller ---
    omnetpp::cModule *sourceTapOrMac = nullptr;
    omnetpp::cModule *sinkMac = nullptr;
    omnetpp::simsignal_t sigPacketSentToLower = -1;
    omnetpp::simsignal_t sigRxPkOk = -1;
    omnetpp::simsignal_t sigRouteAdded = -1;
    omnetpp::simsignal_t sigRouteDeleted = -1;
    omnetpp::simsignal_t sigRouteChanged = -1;

    // --- Öz Zamanlayıcı Mesajları ---
    omnetpp::cMessage *anchorStartMsg = nullptr;
    omnetpp::cMessage *warmupDoneMsg = nullptr;
    omnetpp::cMessage *driftTimerMsg = nullptr;
    omnetpp::cMessage *windowTimerMsg = nullptr;

    // --- Katman 1: Simülasyon Motoru (Real-Time Drift) ---
    bool wallClockAnchored = false;
    std::chrono::steady_clock::time_point wallClockStart;
    std::chrono::steady_clock::time_point prevTickWallTime;
    omnetpp::simtime_t prevTickSimTime = 0;
    double sumAbsDriftMs = 0.0;
    double maxAbsDriftMs = 0.0;
    uint64_t driftSampleCount = 0;

    omnetpp::cOutVector realTimeDriftMsVec;
    omnetpp::cOutVector signedRealTimeLagMsVec;
    omnetpp::cOutVector simSpeedRatioVec;

    // --- Katman 2: Kontrol Düzlemi (Protocol Overhead & Convergence) ---
    uint64_t totalOspfPkts = 0;
    uint64_t totalOspfBytes = 0;
    uint64_t totalBgpPkts = 0;
    uint64_t totalBgpBytes = 0;

    uint64_t windowOspfPkts = 0;
    uint64_t windowOspfBytes = 0;
    uint64_t windowBgpPkts = 0;
    uint64_t windowBgpBytes = 0;

    uint64_t fibUpdatesAfterFailure = 0;
    omnetpp::simtime_t firstFibChangeAfterFailure = -1;
    omnetpp::simtime_t lastFibChangeAfterFailure = -1;

    omnetpp::cOutVector protocolOverheadBytesPerSecVec;
    omnetpp::cOutVector ospfOverheadBytesPerSecVec;
    omnetpp::cOutVector bgpOverheadBytesPerSecVec;
    omnetpp::cOutVector protocolOverheadPktsPerSecVec;
    omnetpp::cOutVector fibConvergenceEventMsVec;

    // --- Katman 3: Veri Düzlemi / QoS (Loss, Delay, Jitter) ---
    uint64_t nextVideoSeqNo = 1;
    std::unordered_map<uint64_t, std::deque<InFlightPacketInfo>> inFlightVideoPkts;

    uint64_t totalVideoTxPkts = 0;
    uint64_t totalVideoRxPkts = 0;
    uint64_t totalVideoLostPkts = 0;

    uint64_t windowVideoRxPkts = 0;
    uint64_t windowVideoRxBytes = 0;
    uint64_t windowVideoLostPkts = 0;

    bool hasPrevDelay = false;
    double prevDelayMs = 0.0;
    double rfc3550JitterMs = 0.0;
    double sumDelayMs = 0.0;
    double maxDelayMs = 0.0;
    double sumJitterMs = 0.0;
    double maxJitterMs = 0.0;

    bool hadPostFailureLoss = false;
    omnetpp::simtime_t firstPostFailureLossTime = -1;
    omnetpp::simtime_t lastPostFailureLossTxTime = -1;
    omnetpp::simtime_t firstRecoveredVideoRxTime = -1;

    omnetpp::cOutVector packetLossRatePercentVec;
    omnetpp::cOutVector lostPacketsPerSecVec;
    omnetpp::cOutVector endToEndDelayMsVec;
    omnetpp::cOutVector jitterMsVec;
    omnetpp::cOutVector videoThroughputKbpsVec;

    // --- Katman 4: Uygulama / VLC QoE (Playout Buffer, Stall, Interruption) ---
    bool playbackStarted = false;
    bool isStalled = false;
    double playoutBufferSec = 0.0;
    uint64_t rxPktsSinceLastTick = 0;
    omnetpp::simtime_t lastVideoRxSimTime = -1;

    double totalStallDurationSec = 0.0;
    double networkInducedStallSec = 0.0;
    double driftInducedStallSec = 0.0;
    uint64_t interruptionCount = 0;

    omnetpp::cOutVector playoutBufferMsVec;
    omnetpp::cOutVector stallActiveVec;

  private:
    bool extractVideoHash(const inet::Packet *packet, uint64_t &outHash, int64_t &outFrameBytes) const;
    void inspectRouterControlPacket(const inet::Packet *packet);
    void handleIngressVideoPacket(const inet::Packet *packet);
    void handleEgressVideoPacket(const inet::Packet *packet);
    void expireLostInFlightPackets(omnetpp::simtime_t now);
    void sampleDriftAndPlayoutBuffer();
    void flushPeriodicWindow();

  protected:
    virtual int numInitStages() const override { return inet::NUM_INIT_STAGES; }
    virtual void initialize(int stage) override;
    virtual void handleMessage(omnetpp::cMessage *msg) override;
    virtual void receiveSignal(omnetpp::cComponent *source, omnetpp::simsignal_t signalID,
                               omnetpp::cObject *obj, omnetpp::cObject *details) override;
    virtual void finish() override;

  public:
    virtual ~HybridMetricsRecorder();
};

} // namespace ag_benzetimi

#endif // AG_BENZETIMI_HYBRIDMETRICSRECORDER_H
