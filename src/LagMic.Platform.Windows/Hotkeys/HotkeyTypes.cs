using System.Windows.Input;

namespace LagMic.Platform.Windows.Hotkeys;

[Flags]
public enum HotkeyModifiers
{
    None = 0,
    Alt = 1,
    Control = 2,
    Shift = 4,
    Windows = 8
}

public enum HotkeyAction
{
    ToggleLag,
    HoldToLag,
    TriggerSevereLag,
    TriggerConnectionCut,
    ReturnToClean
}

public sealed record HotkeyBinding(HotkeyAction Action, HotkeyModifiers Modifiers, Key Key);

public sealed record HotkeyRegistrationFailure(HotkeyBinding Binding, string Reason);

public sealed record HotkeyTrigger(HotkeyAction Action, bool IsPressed);

public static class HotkeyGesture
{
    public static string Format(HotkeyBinding binding)
    {
        var parts = new List<string>(5);
        if (binding.Modifiers.HasFlag(HotkeyModifiers.Control)) parts.Add("Ctrl");
        if (binding.Modifiers.HasFlag(HotkeyModifiers.Alt)) parts.Add("Alt");
        if (binding.Modifiers.HasFlag(HotkeyModifiers.Shift)) parts.Add("Shift");
        if (binding.Modifiers.HasFlag(HotkeyModifiers.Windows)) parts.Add("Win");
        parts.Add(binding.Key.ToString());
        return string.Join('+', parts);
    }

    public static bool TryParse(string? text, HotkeyAction action, out HotkeyBinding binding)
    {
        binding = new HotkeyBinding(action, HotkeyModifiers.None, Key.None);
        if (string.IsNullOrWhiteSpace(text))
        {
            return false;
        }

        var modifiers = HotkeyModifiers.None;
        var key = Key.None;
        foreach (var part in text.Split('+', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries))
        {
            switch (part.ToUpperInvariant())
            {
                case "CTRL":
                case "CONTROL": modifiers |= HotkeyModifiers.Control; continue;
                case "ALT": modifiers |= HotkeyModifiers.Alt; continue;
                case "SHIFT": modifiers |= HotkeyModifiers.Shift; continue;
                case "WIN":
                case "WINDOWS": modifiers |= HotkeyModifiers.Windows; continue;
            }

            if (key != Key.None || !Enum.TryParse(part, ignoreCase: true, out key))
            {
                return false;
            }
        }

        if (modifiers == HotkeyModifiers.None || key is Key.None or Key.LeftCtrl or Key.RightCtrl or Key.LeftAlt or Key.RightAlt
            or Key.LeftShift or Key.RightShift or Key.LWin or Key.RWin)
        {
            return false;
        }

        binding = new HotkeyBinding(action, modifiers, key);
        return true;
    }
}
