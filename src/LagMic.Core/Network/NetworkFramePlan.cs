namespace LagMic.Core.Network;

internal struct NetworkFramePlan
{
    public NetworkConditionState State;
    public float TargetDelayFrames;
    public float Quality;
    public bool StartDropout;
    public int DropoutFrames;
    public bool StartStutter;
    public int StutterFragmentFrames;
    public int StutterRepeatCount;
    public bool StartFreeze;
    public int FreezeFragmentFrames;
    public int FreezeDurationFrames;
    public bool StartCut;
    public int CutFrames;
}
