# Keychron Q11 ANSI (VIA 11). Run in a dedicated, non-elevated pwsh process.
# No keyboard hook, key injection, firmware changes or event log.
param([switch]$Stop)
$ErrorActionPreference = 'Stop'
$name = 'Local\Rime.Q11.Spaces.v1'
if ($Stop) {
    try { $event = [Threading.EventWaitHandle]::OpenExisting($name) }
    catch [Threading.WaitHandleCannotBeOpenedException] { return }
    try { [void]$event.Set() } finally { $event.Dispose() }
    return
}
$created = $false
$event = [Threading.EventWaitHandle]::new($false, 'ManualReset', $name, [ref]$created)
if (!$created) { $event.Dispose(); return }
try {
    # Follow Weasel's actual user directory even when AppData is redirected.
    $dir = [Microsoft.Win32.Registry]::GetValue('HKEY_CURRENT_USER\Software\Rime\Weasel', 'RimeUserDir', $null)
    if (!$dir) { $dir = Join-Path ([Environment]::GetFolderPath('ApplicationData')) 'Rime' }
    if ($dir -notmatch '^[A-Za-z]:[\\/]' -or !(Test-Path -LiteralPath $dir -PathType Container)) { return }
    $path = Join-Path $dir 'Rime-Q11-spaces.v1'
    if ([IO.File]::Exists($path) -and ([IO.File]::GetAttributes($path) -band [IO.FileAttributes]::ReparsePoint)) { return }
    # Task Scheduler may pass BelowNormal to the dedicated pwsh process.
    # Use regular scheduling for the HID poller without changing a caller's shell.
    if ([Environment]::GetCommandLineArgs() -contains $PSCommandPath) {
        $process = [Diagnostics.Process]::GetCurrentProcess()
        try {
            if ($process.PriorityClass -eq 'BelowNormal') { $process.PriorityClass = 'Normal' }
        } catch { Write-Verbose $_.Exception.Message }
        finally { $process.Dispose() }
    }
    Add-Type -TypeDefinition @'
using System;
using System.IO;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Threading;
using Microsoft.Win32.SafeHandles;

public static class Q11Spaces {
    [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
    static extern SafeFileHandle CreateFile(string name, uint access, uint share, IntPtr sa,
                                            uint mode, uint flags, IntPtr template);
    [DllImport("hid.dll")] static extern bool HidD_GetPreparsedData(SafeFileHandle f, out IntPtr data);
    [DllImport("hid.dll")] static extern bool HidD_FreePreparsedData(IntPtr data);
    [DllImport("hid.dll")] static extern int HidP_GetCaps(IntPtr data, [Out] ushort[] caps);

    static void Query(FileStream hid, byte[] request, byte[] reply) {
        using (var timeout = new CancellationTokenSource(700)) {
            hid.WriteAsync(request, 0, 33, timeout.Token).GetAwaiter().GetResult();
            int n = hid.ReadAsync(reply, 0, 33, timeout.Token).GetAwaiter().GetResult();
            if (n != 33 || reply[0] != 0 || reply[1] != request[1] ||
                (request[1] == 2 && reply[2] != 3))
                throw new IOException("Unexpected VIA reply");
        }
    }

    // Keep a confirmed overlap for the press, then briefly after both bars
    // are up because Windows may deliver Space-up after the matrix transition.
    public sealed class Snapshot {
        int current, peak, releasedMask, serial, published = -1;
        long lastWrite, started, released;
        internal bool HasFrameAfter(long ms) => published >= 0 && lastWrite >= ms;
        internal Snapshot NextSession() => new Snapshot { serial = this.serial };

        public string Update(long ms, int mask, long unix) {
            // A direct left/right swap missed a release, not an overlap.
            // The same switch can bounce back for a few ms while a letter is
            // still down. Only debounce that side, never a swap or a second bar.
            if (mask == 0 && current != 0) {
                released = ms;
                releasedMask = current;
            }
            bool rebound = current == 0 && (mask == 1 || mask == 2) &&
                           mask == releasedMask && ms - released <= 12;
            bool newPress = mask != 0 && (current & mask) == 0 && !rebound;
            if (mask != 0) {
                if (newPress) { serial = (serial + 1) % 1000000; started = ms; }
                if (newPress || mask == 3) peak = mask;
            } else if (ms - released > 80) peak = 0;
            current = mask;
            // Bit 2 marks a fresh single press during the Q11's second-space transition.
            int status = (mask == 1 || mask == 2) && ms - started < 40 ? mask + 4 : mask;
            int value = status * 4 + peak;
            if (!newPress && published == value && ms - lastWrite < 500) return null;
            published = value;
            lastWrite = ms;
            return FormattableString.Invariant($"Q1 {unix:D10} {serial:D6} {status}{peak}\n");
        }
    }

    // WaitOne(1) can round up to an entire ~16 ms system tick. A private timer
    // adds a short idle gap without changing the system-wide timer resolution.
    sealed class IdleTimer : WaitHandle {
        [DllImport("kernel32.dll")]
        static extern SafeWaitHandle CreateWaitableTimerExW(IntPtr sa, IntPtr name, uint flags, uint access);
        [DllImport("kernel32.dll")]
        static extern bool SetWaitableTimer(SafeWaitHandle timer, ref long due, int period,
                                            IntPtr callback, IntPtr arg, bool resume);
        public IdleTimer() {
            const uint highResolution = 2, modifyAndWait = 0x100002;
            SafeWaitHandle = CreateWaitableTimerExW(IntPtr.Zero, IntPtr.Zero, highResolution, modifyAndWait);
        }
        public void Pause() {
            // A relative 0.5 ms request adds about 1 ms here. Keep normal polling
            // if the Windows version does not support high-resolution timers.
            long due = -5000;
            if (!SafeWaitHandle.IsInvalid &&
                SetWaitableTimer(SafeWaitHandle, ref due, 0, IntPtr.Zero, IntPtr.Zero, false))
                WaitOne(10);
        }
    }

    public static void Run(string device, string path, WaitHandle stop) {
        var state = new Snapshot();
        long retryAfterMs = 0;
        while (!stop.WaitOne(0)) {
            try {
                Poll(device, path, stop, state);
                return;
            } catch (OperationCanceledException) when (state.HasFrameAfter(retryAfterMs)) {
                // Reopen and handshake once on a timeout. Only rearm after 15 s of
                // polling on the new handle. Carry over the serial, never the keys.
                state = state.NextSession();
                retryAfterMs = 15000;
            }
        }
    }

    static void Poll(string device, string path, WaitHandle stop, Snapshot state) {
        using (var h = CreateFile(device, 0xc0000000, 3, IntPtr.Zero, 3, 0x40000000, IntPtr.Zero)) {
            IntPtr data;
            if (h.IsInvalid || !HidD_GetPreparsedData(h, out data)) throw new IOException("No Q11");
            var caps = new ushort[48];
            try {
                if (HidP_GetCaps(data, caps) != 0x110000 || caps[1] != 0xff60 ||
                    caps[0] != 0x61 || caps[2] != 33 || caps[3] != 33)
                    throw new IOException("Unexpected HID interface");
            } finally { HidD_FreePreparsedData(data); }
            using (var hid = new FileStream(h, FileAccess.ReadWrite, 1, true)) {
                var request = new byte[33];
                var reply = new byte[33];
                request[1] = 1;
                Query(hid, request, reply);
                if (reply[2] != 0 || reply[3] != 11) throw new IOException("Expected VIA v11");
                request[1] = 2;
                request[2] = 3;
                var clock = Stopwatch.StartNew();
                long activeUntil = 0;
                using (var idle = new IdleTimer())
                using (var output = new FileStream(path, FileMode.Create, FileAccess.Write, FileShare.Read, 1)) {
                    File.SetAttributes(path, FileAttributes.Temporary);
                    try {
                        while (!stop.WaitOne(0)) {
                            if (clock.ElapsedMilliseconds >= activeUntil) idle.Pause();
                            Query(hid, request, reply);
                            int mask = ((reply[14] & 64) != 0 ? 1 : 0) | ((reply[26] & 2) != 0 ? 2 : 0);
                            Array.Clear(reply, 0, reply.Length);
                            long ms = clock.ElapsedMilliseconds;
                            if (mask != 0) activeUntil = ms + 1500;
                            var frame = state.Update(ms, mask, DateTimeOffset.UtcNow.ToUnixTimeSeconds());
                            if (frame == null) continue;
                            var bytes = System.Text.Encoding.ASCII.GetBytes(frame);
                            output.Position = 0;
                            output.Write(bytes, 0, bytes.Length);
                        }
                    } finally { output.SetLength(0); }
                }
            }
        }
    }
}
'@
    $retrySeconds = 15
    while (!$event.WaitOne(0)) {
        $interfaces = @(& "$env:SystemRoot\System32\pnputil.exe" /enum-interfaces /class '{4D1E55B2-F16F-11CF-88CB-001111000030}' /enabled |
            ForEach-Object {
                if ($_ -match '(\\\\\?\\HID#VID_3434&PID_01E0&MI_01#[^ ]+?#\{4d1e55b2-f16f-11cf-88cb-001111000030\})') { $Matches[1] }
            })
        if ($interfaces.Count -eq 1) {
            $retrySeconds = 15
            try { [Q11Spaces]::Run($interfaces[0], $path, $event) }
            catch { Write-Verbose $_.Exception.Message }
        }
        if ($event.WaitOne($retrySeconds * 1000)) { break }
        $retrySeconds = [Math]::Min(300, $retrySeconds * 2)
    }
} finally { $event.Dispose() }
