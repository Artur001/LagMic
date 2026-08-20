namespace LagMic.Core.Network;

public enum NetworkConditionState
{
    Good,
    MinorJitter,
    Congested,
    PacketLoss,
    LatencySpike,
    ConnectionCut,
    Recovery,
}
