@echo off
:: ============================================================================
::  OFF_SCREEN USER SETTINGS  (All timings are in milliseconds: 1000 ms = 1 sec)
::  Edit the values on the right of '=' and save. Takes effect on next run.
:: ============================================================================

:: Max time to wait for hotkey release (Ctrl+Alt+Num0) before turning screen off
set "CFG_KEY_RELEASE_MAX_MS=2500"

:: Grace period after initial screen-off before anti-mouse-bump watcher activates
set "CFG_INIT_GRACE_MS=2200"

:: How long mouse must stay still after an accidental bump before re-off
set "CFG_MOUSE_SETTLE_MS=2000"

:: Minimum cooldown between two screen-off commands (prevents display stutter)
set "CFG_REOFF_COOLDOWN_MS=3200"

:: Watcher check interval for mouse movement and display state
set "CFG_WATCH_POLL_MS=350"

:: Max time to wait for monitor wake confirmation on click/keypress
set "CFG_WAKE_TIMEOUT_MS=1200"

:: Retry interval between wake pulses until display confirms ON
set "CFG_WAKE_RETRY_MS=120"

:: Temporarily bypass Sign-in ONLY while Off_Screen is running (1 = Yes, 0 = No)
set "CFG_SKIP_SIGNIN_LOCK=1"

:: ============================================================================
::  CORE ENGINE (No need to edit below this line)
:: ============================================================================
set "SELF=%~f0"
set "ARG=%~1"
powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -Command "$m='::#PS_'+'START#'; Invoke-Expression ((Get-Content -LiteralPath $env:SELF -Raw) -split $m, 2)[1]"
exit /b
::#PS_START#
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

function Get-CfgInt([string]$Name, [int]$Default, [int]$Min = 0) {
    $raw = [Environment]::GetEnvironmentVariable($Name)
    $val = 0
    if (-not [string]::IsNullOrWhiteSpace($raw) -and [int]::TryParse($raw.Trim(), [ref]$val)) {
        if ($val -ge $Min) { return $val }
    }
    return $Default
}

$cfgKeyReleaseMax = Get-CfgInt 'CFG_KEY_RELEASE_MAX_MS' 2500 0
$cfgInitGrace     = Get-CfgInt 'CFG_INIT_GRACE_MS'      2200 500
$cfgMouseSettle   = Get-CfgInt 'CFG_MOUSE_SETTLE_MS'    2000 200
$cfgReoffCooldown = Get-CfgInt 'CFG_REOFF_COOLDOWN_MS'  3200 500
$cfgWatchPoll     = Get-CfgInt 'CFG_WATCH_POLL_MS'      350  50
$cfgWakeTimeout   = Get-CfgInt 'CFG_WAKE_TIMEOUT_MS'    1200 200
$cfgWakeRetry     = Get-CfgInt 'CFG_WAKE_RETRY_MS'      120  30
$cfgSkipSignIn    = (Get-CfgInt 'CFG_SKIP_SIGNIN_LOCK'  1    0) -ne 0

function Show-OffScreenError([string]$Message) {
    $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    $winW = 480
    $winH = 175
    $bg = [System.Drawing.Color]::FromArgb(32, 32, 32)

    $f = New-Object System.Windows.Forms.Form
    $f.FormBorderStyle = 'None'
    $f.StartPosition = 'Manual'
    $f.Size = New-Object System.Drawing.Size($winW, $winH)
    $f.Location = New-Object System.Drawing.Point(($wa.Right - $winW - 12), ($wa.Bottom - $winH - 12))
    $f.BackColor = $bg
    $f.TopMost = $true
    $f.ShowInTaskbar = $false
    $f.KeyPreview = $true

    $hdr = New-Object System.Windows.Forms.Panel
    $hdr.Dock = 'Top'
    $hdr.Height = 32
    $hdr.BackColor = [System.Drawing.Color]::FromArgb(42, 42, 42)
    $hdr.Padding = New-Object System.Windows.Forms.Padding(12, 0, 6, 0)

    $lbl = New-Object System.Windows.Forms.Label
    $lbl.Text = 'Off Screen - Error'
    $lbl.ForeColor = [System.Drawing.Color]::Tomato
    $lbl.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 9.5)
    $lbl.Dock = 'Fill'
    $lbl.TextAlign = 'MiddleLeft'

    $btnX = New-Object System.Windows.Forms.Button
    $btnX.Text = [char]0x2715
    $btnX.Dock = 'Right'
    $btnX.Width = 30
    $btnX.FlatStyle = 'Flat'
    $btnX.FlatAppearance.BorderSize = 0
    $btnX.BackColor = [System.Drawing.Color]::Transparent
    $btnX.ForeColor = [System.Drawing.Color]::Gainsboro
    $btnX.Add_Click({ $f.Close() })

    $hdr.Controls.Add($lbl)
    $hdr.Controls.Add($btnX)

    $tb = New-Object System.Windows.Forms.RichTextBox
    $tb.Dock = 'Fill'
    $tb.BackColor = $bg
    $tb.ForeColor = [System.Drawing.Color]::Salmon
    $tb.Font = New-Object System.Drawing.Font('Consolas', 9.5)
    $tb.BorderStyle = 'None'
    $tb.ReadOnly = $true
    $tb.Text = "$Message`r`n`r`nPress any key or click to close."

    $body = New-Object System.Windows.Forms.Panel
    $body.Dock = 'Fill'
    $body.Padding = New-Object System.Windows.Forms.Padding(12, 10, 12, 10)
    $body.Controls.Add($tb)

    $f.Controls.Add($body)
    $f.Controls.Add($hdr)
    $f.Add_KeyDown({ $f.Close() })
    $tb.Add_MouseDown({ $f.Close() })
    $f.Add_Deactivate({ $f.Close() })
    [void]$f.ShowDialog()
}

$createdNew = $false
$mutex = New-Object System.Threading.Mutex($true, 'Local\OffScreen_Portable_Guard', [ref]$createdNew)
if (-not $createdNew) { exit 0 }

try {
    $folder = [System.IO.Path]::GetDirectoryName($env:SELF)
    $markerPath = [System.IO.Path]::Combine($folder, '.offscreen_task_path')

    $isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    if (-not $isAdmin) {
        $vbs = [System.IO.Path]::ChangeExtension($env:SELF, '.vbs')
        if (Test-Path -LiteralPath $vbs) {
            Start-Process 'wscript.exe' -ArgumentList "`"$vbs`""
            exit 0
        }
        throw 'Administrator rights required. Run Off_Screen.vbs instead.'
    }

    if ($env:ARG -eq '--uninstall-run') {
        Unregister-ScheduledTask -TaskName 'Off_Screen_Hardware' -Confirm:$false -ErrorAction SilentlyContinue
        Unregister-ScheduledTask -TaskName 'AutoLock_On_Sleep_Hibernate' -Confirm:$false -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $markerPath -Force -ErrorAction SilentlyContinue
        & powercfg /SETACVALUEINDEX SCHEME_CURRENT SUB_NONE CONSOLELOCK 1 | Out-Null
        & powercfg /SETDCVALUEINDEX SCHEME_CURRENT SUB_NONE CONSOLELOCK 1 | Out-Null
        & powercfg /SETACTIVE SCHEME_CURRENT | Out-Null
        exit 0
    }

    if ($env:ARG -eq '--install') {
        $vbsPath = [System.IO.Path]::ChangeExtension($env:SELF, '.vbs')
        $userId = [Security.Principal.WindowsIdentity]::GetCurrent().Name

        Unregister-ScheduledTask -TaskName 'AutoLock_On_Sleep_Hibernate' -Confirm:$false -ErrorAction SilentlyContinue

        $action = New-ScheduledTaskAction -Execute 'wscript.exe' -Argument "`"$vbsPath`" --run"
        $principal = New-ScheduledTaskPrincipal -UserId $userId -LogonType Interactive -RunLevel Highest
        $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Hours 24) -MultipleInstances IgnoreNew

        $cimClass = Get-CimClass -ClassName MSFT_TaskEventTrigger -Namespace Root/Microsoft/Windows/TaskScheduler
        $trigger = New-CimInstance -CimClass $cimClass -ClientOnly
        $trigger.Subscription = "<QueryList><Query Id='0' Path='Application'><Select Path='Application'>*[System[Provider[@Name='WSH'] and (EventID=4)]] and *[EventData[Data='OFF_SCREEN_HARDWARE_TRIGGER']]</Select></Query></QueryList>"
        $trigger.Enabled = $true

        Register-ScheduledTask -TaskName 'Off_Screen_Hardware' -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Force | Out-Null

        try {
            $sched = New-Object -ComObject 'Schedule.Service'
            $sched.Connect()
            $t = $sched.GetFolder('\').GetTask('Off_Screen_Hardware')
            $sddl = $t.GetSecurityDescriptor(0x4)
            if ($sddl -notmatch 'GRGX;;;AU' -and $sddl -notmatch '0x1200a9;;;AU') {
                $sddl = $sddl + '(A;;GRGX;;;AU)'
                $t.SetSecurityDescriptor($sddl, 0)
            }
        } catch {}

        if (Test-Path -LiteralPath $markerPath) { (Get-Item -LiteralPath $markerPath -Force).Attributes = 'Normal' }
        Set-Content -LiteralPath $markerPath -Value $env:SELF -Encoding ASCII
        (Get-Item -LiteralPath $markerPath -Force).Attributes = 'Hidden'
    }

    Add-Type -ReferencedAssemblies @('System.Windows.Forms', 'System.Drawing') -TypeDefinition @'
using System;
using System.Diagnostics;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Windows.Forms;

public class PortableScreenOff : Form {
    private const int WM_SYSCOMMAND = 0x0112;
    private const int SC_MONITORPOWER = 0xF170;
    private const int MONITOR_ON = -1;
    private const int MONITOR_OFF = 2;
    private static readonly IntPtr HWND_BROADCAST = (IntPtr)0xFFFF;

    private const int WM_POWERBROADCAST = 0x0218;
    private const int PBT_APMSUSPEND = 0x0004;
    private const int PBT_POWERSETTINGCHANGE = 0x8013;

    private const uint ES_CONTINUOUS = 0x80000000;
    private const uint ES_SYSTEM_REQUIRED = 0x00000001;
    private const uint ES_DISPLAY_REQUIRED = 0x00000002;

    private const int WH_KEYBOARD_LL = 13;
    private const int WH_MOUSE_LL = 14;
    private const int WM_KEYDOWN = 0x0100;
    private const int WM_SYSKEYDOWN = 0x0104;
    private const int WM_MOUSEMOVE = 0x0200;
    private const int WM_LBUTTONDOWN = 0x0201;
    private const int WM_RBUTTONDOWN = 0x0204;
    private const int WM_MBUTTONDOWN = 0x0207;
    private const int WM_MOUSEWHEEL = 0x020A;
    private const int WM_XBUTTONDOWN = 0x020B;

    private const uint INPUT_KEYBOARD = 1;
    private const uint KEYEVENTF_KEYUP = 0x0002;

    private static Guid GUID_CONSOLE_DISPLAY_STATE = new Guid("6FE69556-704A-47A0-8F24-C28D936FDA47");
    private static Guid GUID_SUB_NONE = new Guid("fea3413e-7e05-4911-9a71-700331f1c294");
    private static Guid GUID_CONSOLELOCK = new Guid("0e796bdb-100d-47d6-a2d5-f7d2daa51f51");

    [StructLayout(LayoutKind.Sequential)]
    private struct MOUSEINPUT {
        public int dx; public int dy; public uint mouseData; public uint dwFlags; public uint time; public IntPtr dwExtraInfo;
    }
    [StructLayout(LayoutKind.Sequential)]
    private struct KEYBDINPUT {
        public ushort wVk; public ushort wScan; public uint dwFlags; public uint time; public IntPtr dwExtraInfo;
    }
    [StructLayout(LayoutKind.Sequential)]
    private struct HARDWAREINPUT {
        public uint uMsg; public ushort wParamL; public ushort wParamH;
    }
    [StructLayout(LayoutKind.Explicit)]
    private struct INPUTUNION {
        [FieldOffset(0)] public MOUSEINPUT mi;
        [FieldOffset(0)] public KEYBDINPUT ki;
        [FieldOffset(0)] public HARDWAREINPUT hi;
    }
    [StructLayout(LayoutKind.Sequential)]
    private struct INPUT {
        public uint type;
        public INPUTUNION U;
    }

    private delegate IntPtr HookProc(int nCode, IntPtr wParam, IntPtr lParam);
    private HookProc _kbProc;
    private HookProc _msProc;
    private IntPtr _kbHook = IntPtr.Zero;
    private IntPtr _msHook = IntPtr.Zero;
    private IntPtr _powerNotify = IntPtr.Zero;

    private System.Windows.Forms.Timer _watchTimer;
    private System.Windows.Forms.Timer _wakeTimer;
    private Stopwatch _sw;
    private Stopwatch _wakeSw;
    private Point _lastCursorPos;

    private readonly int _initGraceMs;
    private readonly int _mouseSettleMs;
    private readonly int _reoffCooldownMs;
    private readonly int _wakeTimeoutMs;
    private readonly bool _skipSignInLock;

    private int _displayState = 1;
    private long _lastMouseMs = 0;
    private long _lastOffMs = 0;
    private bool _lockDisabledByUs = false;
    private volatile bool _waking = false;
    private volatile bool _exiting = false;

    [DllImport("user32.dll")]
    private static extern IntPtr SendMessage(IntPtr hWnd, int Msg, IntPtr wParam, IntPtr lParam);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool PostMessage(IntPtr hWnd, int Msg, IntPtr wParam, IntPtr lParam);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern uint SendInput(uint nInputs, INPUT[] pInputs, int cbSize);

    [DllImport("user32.dll")]
    private static extern bool LockWorkStation();

    [DllImport("kernel32.dll")]
    private static extern uint SetThreadExecutionState(uint esFlags);

    [DllImport("kernel32.dll")]
    private static extern IntPtr LocalFree(IntPtr hMem);

    [DllImport("powrprof.dll")]
    private static extern uint PowerGetActiveScheme(IntPtr UserRootPowerKey, out IntPtr ActivePolicyGuid);

    [DllImport("powrprof.dll")]
    private static extern uint PowerWriteACValueIndex(IntPtr RootPowerKey, ref Guid SchemeGuid, ref Guid SubGroupOfPowerSettingsGuid, ref Guid PowerSettingGuid, uint AcValueIndex);

    [DllImport("powrprof.dll")]
    private static extern uint PowerWriteDCValueIndex(IntPtr RootPowerKey, ref Guid SchemeGuid, ref Guid SubGroupOfPowerSettingsGuid, ref Guid PowerSettingGuid, uint DcValueIndex);

    [DllImport("powrprof.dll")]
    private static extern uint PowerSetActiveScheme(IntPtr UserRootPowerKey, ref Guid SchemeGuid);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern IntPtr SetWindowsHookEx(int idHook, HookProc lpfn, IntPtr hMod, uint dwThreadId);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool UnhookWindowsHookEx(IntPtr hhk);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern IntPtr CallNextHookEx(IntPtr hhk, int nCode, IntPtr wParam, IntPtr lParam);

    [DllImport("kernel32.dll", CharSet = CharSet.Auto)]
    private static extern IntPtr GetModuleHandle(string lpModuleName);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern IntPtr RegisterPowerSettingNotification(IntPtr hRecipient, ref Guid PowerSettingGuid, int Flags);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool UnregisterPowerSettingNotification(IntPtr Handle);

    [DllImport("user32.dll")]
    public static extern short GetAsyncKeyState(int vKey);

    public PortableScreenOff(int watchPollMs, int initGraceMs, int mouseSettleMs, int reoffCooldownMs, int wakeRetryMs, int wakeTimeoutMs, bool skipSignInLock) {
        _initGraceMs = initGraceMs;
        _mouseSettleMs = mouseSettleMs;
        _reoffCooldownMs = reoffCooldownMs;
        _wakeTimeoutMs = wakeTimeoutMs;
        _skipSignInLock = skipSignInLock;

        this.FormBorderStyle = FormBorderStyle.None;
        this.ShowInTaskbar = false;
        this.Opacity = 0;
        this.Size = new Size(1, 1);
        this.StartPosition = FormStartPosition.Manual;
        this.Location = new Point(-32000, -32000);

        _kbProc = KeyboardCallback;
        _msProc = MouseCallback;
        _sw = Stopwatch.StartNew();
        _wakeSw = new Stopwatch();

        _watchTimer = new System.Windows.Forms.Timer();
        _watchTimer.Interval = watchPollMs;
        _watchTimer.Tick += WatchTimer_Tick;

        _wakeTimer = new System.Windows.Forms.Timer();
        _wakeTimer.Interval = wakeRetryMs;
        _wakeTimer.Tick += WakeTimer_Tick;
    }

    private void SetConsoleLock(uint val) {
        IntPtr pGuid = IntPtr.Zero;
        try {
            if (PowerGetActiveScheme(IntPtr.Zero, out pGuid) == 0 && pGuid != IntPtr.Zero) {
                Guid scheme = (Guid)Marshal.PtrToStructure(pGuid, typeof(Guid));
                PowerWriteACValueIndex(IntPtr.Zero, ref scheme, ref GUID_SUB_NONE, ref GUID_CONSOLELOCK, val);
                PowerWriteDCValueIndex(IntPtr.Zero, ref scheme, ref GUID_SUB_NONE, ref GUID_CONSOLELOCK, val);
                PowerSetActiveScheme(IntPtr.Zero, ref scheme);
                _lockDisabledByUs = (val == 0);
            }
        } catch {
        } finally {
            if (pGuid != IntPtr.Zero) LocalFree(pGuid);
        }
    }

    protected override void OnShown(EventArgs e) {
        base.OnShown(e);
        SetThreadExecutionState(ES_CONTINUOUS | ES_SYSTEM_REQUIRED);
        if (_skipSignInLock) {
            SetConsoleLock(0);
        }

        IntPtr hMod = GetModuleHandle(null);
        _kbHook = SetWindowsHookEx(WH_KEYBOARD_LL, _kbProc, hMod, 0);
        _msHook = SetWindowsHookEx(WH_MOUSE_LL, _msProc, hMod, 0);
        _powerNotify = RegisterPowerSettingNotification(this.Handle, ref GUID_CONSOLE_DISPLAY_STATE, 0);

        _lastCursorPos = Cursor.Position;
        _sw.Restart();
        _lastMouseMs = 0;
        TurnDisplayOff();
        _watchTimer.Start();
    }

    private void TurnDisplayOff() {
        if (_waking || _exiting) return;
        _lastOffMs = _sw.ElapsedMilliseconds;
        SendMessage(this.Handle, WM_SYSCOMMAND, (IntPtr)SC_MONITORPOWER, (IntPtr)MONITOR_OFF);
    }

    private void WatchTimer_Tick(object sender, EventArgs e) {
        if (_waking || _exiting) return;
        long now = _sw.ElapsedMilliseconds;

        Point cur = Cursor.Position;
        if (cur != _lastCursorPos) {
            _lastCursorPos = cur;
            _lastMouseMs = now;
            return;
        }

        if (now < _initGraceMs) return;
        if (_displayState != 0 && (now - _lastMouseMs) >= _mouseSettleMs && (now - _lastOffMs) >= _reoffCooldownMs) {
            TurnDisplayOff();
        }
    }

    private void TriggerWake() {
        if (_waking || _exiting) return;
        _waking = true;
        _watchTimer.Stop();
        UnhookInputs();
        try { this.BeginInvoke((MethodInvoker)StartWakeSequence); } catch { StartWakeSequence(); }
    }

    private void StartWakeSequence() {
        if (_exiting) return;
        _wakeSw.Restart();
        PulseDisplayOn();
        _wakeTimer.Start();
    }

    private void PulseDisplayOn() {
        SetThreadExecutionState(ES_CONTINUOUS | ES_SYSTEM_REQUIRED | ES_DISPLAY_REQUIRED);
        PostMessage(HWND_BROADCAST, WM_SYSCOMMAND, (IntPtr)SC_MONITORPOWER, (IntPtr)MONITOR_ON);
        INPUT[] inp = new INPUT[1];
        inp[0].type = INPUT_KEYBOARD;
        inp[0].U.ki.wVk = 0xFF;
        inp[0].U.ki.dwFlags = KEYEVENTF_KEYUP;
        SendInput(1, inp, Marshal.SizeOf(typeof(INPUT)));
    }

    private void WakeTimer_Tick(object sender, EventArgs e) {
        if (_exiting) return;
        if (_displayState == 1 || _wakeSw.ElapsedMilliseconds >= _wakeTimeoutMs) {
            _wakeTimer.Stop();
            FinishAndExit();
            return;
        }
        PulseDisplayOn();
    }

    private void FinishAndExit() {
        if (_exiting) return;
        _exiting = true;
        Cleanup();
        this.Close();
    }

    private IntPtr KeyboardCallback(int nCode, IntPtr wParam, IntPtr lParam) {
        if (nCode >= 0 && !_waking && !_exiting) {
            int msg = wParam.ToInt32();
            if (msg == WM_KEYDOWN || msg == WM_SYSKEYDOWN) {
                TriggerWake();
            }
        }
        return CallNextHookEx(_kbHook, nCode, wParam, lParam);
    }

    private IntPtr MouseCallback(int nCode, IntPtr wParam, IntPtr lParam) {
        if (nCode >= 0 && !_waking && !_exiting) {
            int msg = wParam.ToInt32();
            if (msg == WM_LBUTTONDOWN || msg == WM_RBUTTONDOWN || msg == WM_MBUTTONDOWN || msg == WM_XBUTTONDOWN) {
                TriggerWake();
            } else if (msg == WM_MOUSEMOVE || msg == WM_MOUSEWHEEL) {
                _lastMouseMs = _sw.ElapsedMilliseconds;
            }
        }
        return CallNextHookEx(_msHook, nCode, wParam, lParam);
    }

    protected override void WndProc(ref Message m) {
        if (m.Msg == WM_POWERBROADCAST) {
            int wp = m.WParam.ToInt32();
            if (wp == PBT_POWERSETTINGCHANGE && m.LParam != IntPtr.Zero) {
                int dataLen = Marshal.ReadInt32(m.LParam, 16);
                if (dataLen >= 4) {
                    _displayState = Marshal.ReadInt32(m.LParam, 20);
                    if (_waking && _displayState == 1 && !_exiting) {
                        _wakeTimer.Stop();
                        FinishAndExit();
                    }
                }
            } else if (wp == PBT_APMSUSPEND) {
                if (_lockDisabledByUs) SetConsoleLock(1);
                LockWorkStation();
                FinishAndExit();
            }
        }
        base.WndProc(ref m);
    }

    private void UnhookInputs() {
        if (_kbHook != IntPtr.Zero) { UnhookWindowsHookEx(_kbHook); _kbHook = IntPtr.Zero; }
        if (_msHook != IntPtr.Zero) { UnhookWindowsHookEx(_msHook); _msHook = IntPtr.Zero; }
    }

    private void Cleanup() {
        UnhookInputs();
        if (_powerNotify != IntPtr.Zero) { UnregisterPowerSettingNotification(_powerNotify); _powerNotify = IntPtr.Zero; }
        if (_lockDisabledByUs) {
            SetConsoleLock(1);
        }
        SetThreadExecutionState(ES_CONTINUOUS);
    }

    protected override void OnFormClosed(FormClosedEventArgs e) {
        Cleanup();
        base.OnFormClosed(e);
    }
}
'@

    if ($cfgKeyReleaseMax -gt 0) {
        $wait = [System.Diagnostics.Stopwatch]::StartNew()
        while ($wait.ElapsedMilliseconds -lt $cfgKeyReleaseMax) {
            $held = $false
            foreach ($vk in @(0x01, 0x02, 0x04, 0x10, 0x11, 0x12, 0x2D, 0x60)) {
                if (([PortableScreenOff]::GetAsyncKeyState($vk) -band 0x8000) -ne 0) { $held = $true; break }
            }
            if (-not $held) { break }
            Start-Sleep -Milliseconds 25
        }
    }

    $app = New-Object PortableScreenOff($cfgWatchPoll, $cfgInitGrace, $cfgMouseSettle, $cfgReoffCooldown, $cfgWakeRetry, $cfgWakeTimeout, $cfgSkipSignIn)
    [System.Windows.Forms.Application]::Run($app)
} catch {
    Show-OffScreenError $_.Exception.Message
} finally {
    try { $mutex.ReleaseMutex() } catch {}
    $mutex.Dispose()
}