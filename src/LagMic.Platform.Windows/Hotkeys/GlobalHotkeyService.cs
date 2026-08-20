using System.ComponentModel;
using System.Runtime.InteropServices;
using System.Windows.Input;
using System.Windows.Interop;

namespace LagMic.Platform.Windows.Hotkeys;

public sealed class GlobalHotkeyService : IDisposable
{
    private const int WmHotkey = 0x0312;
    private const int WhKeyboardLl = 13;
    private const int WmKeyDown = 0x0100;
    private const int WmKeyUp = 0x0101;
    private const int WmSysKeyDown = 0x0104;
    private const int WmSysKeyUp = 0x0105;
    private readonly Dictionary<int, HotkeyBinding> _registrations = [];
    private readonly LowLevelKeyboardProc _keyboardCallback;
    private HwndSource? _source;
    private nint _keyboardHook;
    private HotkeyBinding? _holdBinding;
    private bool _holdPressed;
    private int _nextId = 0x4C4D;

    public GlobalHotkeyService() => _keyboardCallback = KeyboardProc;

    public event EventHandler<HotkeyTrigger>? Triggered;

    public void Attach(nint windowHandle)
    {
        if (_source is not null)
        {
            throw new InvalidOperationException("The hotkey service is already attached.");
        }

        _source = HwndSource.FromHwnd(windowHandle)
            ?? throw new InvalidOperationException("No WPF window source exists for the supplied handle.");
        _source.AddHook(WindowProc);
    }

    public IReadOnlyList<HotkeyRegistrationFailure> ReplaceBindings(IEnumerable<HotkeyBinding> bindings)
    {
        EnsureAttached();
        UnregisterAll();

        var failures = new List<HotkeyRegistrationFailure>();
        var gestures = new HashSet<(HotkeyModifiers Modifiers, Key Key)>();
        foreach (var binding in bindings.Distinct())
        {
            if (binding.Modifiers == HotkeyModifiers.None || binding.Key is Key.None or Key.LWin or Key.RWin)
            {
                failures.Add(new(binding, "Choose at least one modifier and a non-reserved key."));
                continue;
            }

            if (!gestures.Add((binding.Modifiers, binding.Key)))
            {
                failures.Add(new(binding, "That gesture is already assigned to another LagMic action."));
                continue;
            }

            if (binding.Action == HotkeyAction.HoldToLag)
            {
                if (_holdBinding is not null)
                {
                    failures.Add(new(binding, "Only one hold-to-lag binding can be active."));
                    continue;
                }

                _holdBinding = binding;
                continue;
            }

            var id = _nextId++;
            var virtualKey = KeyInterop.VirtualKeyFromKey(binding.Key);
            if (!RegisterHotKey(_source!.Handle, id, (uint)binding.Modifiers | 0x4000u, (uint)virtualKey))
            {
                failures.Add(new(binding, new Win32Exception(Marshal.GetLastWin32Error()).Message));
                continue;
            }

            _registrations.Add(id, binding);
        }

        if (_holdBinding is not null)
        {
            _keyboardHook = SetWindowsHookEx(WhKeyboardLl, _keyboardCallback, GetModuleHandle(null), 0);
            if (_keyboardHook == 0)
            {
                failures.Add(new(_holdBinding, new Win32Exception(Marshal.GetLastWin32Error()).Message));
                _holdBinding = null;
            }
        }

        return failures;
    }

    public void Dispose()
    {
        UnregisterAll();
        if (_source is not null)
        {
            _source.RemoveHook(WindowProc);
            _source = null;
        }
    }

    private nint WindowProc(nint hwnd, int message, nint wParam, nint lParam, ref bool handled)
    {
        if (message == WmHotkey && _registrations.TryGetValue(wParam.ToInt32(), out var binding))
        {
            Triggered?.Invoke(this, new HotkeyTrigger(binding.Action, true));
            handled = true;
        }

        return 0;
    }

    private void UnregisterAll()
    {
        if (_keyboardHook != 0)
        {
            UnhookWindowsHookEx(_keyboardHook);
            _keyboardHook = 0;
        }

        if (_holdPressed)
        {
            _holdPressed = false;
            Triggered?.Invoke(this, new HotkeyTrigger(HotkeyAction.HoldToLag, false));
        }

        _holdBinding = null;
        if (_source is null)
        {
            _registrations.Clear();
            return;
        }

        foreach (var id in _registrations.Keys)
        {
            UnregisterHotKey(_source.Handle, id);
        }

        _registrations.Clear();
    }

    private nint KeyboardProc(int code, nint wParam, nint lParam)
    {
        if (code >= 0 && _holdBinding is not null)
        {
            var data = Marshal.PtrToStructure<KbdLlHookStruct>(lParam);
            var expectedKey = KeyInterop.VirtualKeyFromKey(_holdBinding.Key);
            if (data.VirtualKeyCode == expectedKey)
            {
                var message = wParam.ToInt32();
                if ((message is WmKeyDown or WmSysKeyDown) && !_holdPressed && AreModifiersPressed(_holdBinding.Modifiers))
                {
                    _holdPressed = true;
                    Triggered?.Invoke(this, new HotkeyTrigger(HotkeyAction.HoldToLag, true));
                }
                else if ((message is WmKeyUp or WmSysKeyUp) && _holdPressed)
                {
                    _holdPressed = false;
                    Triggered?.Invoke(this, new HotkeyTrigger(HotkeyAction.HoldToLag, false));
                }
            }
        }

        return CallNextHookEx(_keyboardHook, code, wParam, lParam);
    }

    private static bool AreModifiersPressed(HotkeyModifiers modifiers) =>
        (!modifiers.HasFlag(HotkeyModifiers.Control) || IsKeyPressed(0x11)) &&
        (!modifiers.HasFlag(HotkeyModifiers.Alt) || IsKeyPressed(0x12)) &&
        (!modifiers.HasFlag(HotkeyModifiers.Shift) || IsKeyPressed(0x10)) &&
        (!modifiers.HasFlag(HotkeyModifiers.Windows) || IsKeyPressed(0x5B) || IsKeyPressed(0x5C));

    private static bool IsKeyPressed(int virtualKey) => (GetAsyncKeyState(virtualKey) & 0x8000) != 0;

    private delegate nint LowLevelKeyboardProc(int code, nint wParam, nint lParam);

    [StructLayout(LayoutKind.Sequential)]
    private readonly struct KbdLlHookStruct
    {
        public readonly int VirtualKeyCode;
        public readonly int ScanCode;
        public readonly int Flags;
        public readonly int Time;
        public readonly nint ExtraInfo;
    }

    private void EnsureAttached()
    {
        if (_source is null)
        {
            throw new InvalidOperationException("Attach the service to a window before registering hotkeys.");
        }
    }

    [DllImport("user32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool RegisterHotKey(nint windowHandle, int id, uint modifiers, uint virtualKey);

    [DllImport("user32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool UnregisterHotKey(nint windowHandle, int id);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern nint SetWindowsHookEx(int hookId, LowLevelKeyboardProc callback, nint module, uint threadId);

    [DllImport("user32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool UnhookWindowsHookEx(nint hook);

    [DllImport("user32.dll")]
    private static extern nint CallNextHookEx(nint hook, int code, nint wParam, nint lParam);

    [DllImport("user32.dll")]
    private static extern short GetAsyncKeyState(int virtualKey);

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)]
    private static extern nint GetModuleHandle(string? moduleName);
}
