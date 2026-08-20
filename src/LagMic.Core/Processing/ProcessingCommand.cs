namespace LagMic.Core.Processing;

public enum ProcessingCommandType
{
    ToggleLag,
    EnableLag,
    DisableLag,
    TriggerSevereLag,
    TriggerConnectionCut,
}

public readonly record struct ProcessingCommand(ProcessingCommandType Type);
