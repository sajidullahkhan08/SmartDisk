# Capture the initial empty state (no scan) for visual verification.
# Usage: powershell -NoProfile -File tools/shoot_empty.ps1 [-Exe target\release\smartdisk.exe]
param(
    [string]$Exe = 'target\release\smartdisk.exe',
    [string]$OutDir = 'target/perf'
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class ShotEmpty {
    [StructLayout(LayoutKind.Sequential)]
    public struct RECT { public int Left, Top, Right, Bottom; }
    [StructLayout(LayoutKind.Sequential)]
    public struct POINT { public int X, Y; }
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT rect);
    [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr hWnd, IntPtr hdc, uint flags);
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] public static extern void mouse_event(uint flags, uint dx, uint dy, uint data, UIntPtr extra);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr hWnd, ref POINT pt);
}
"@

$exePath = (Resolve-Path $Exe).Path
$env:SLINT_BACKEND = 'winit-software'
$p = Start-Process -FilePath $exePath -PassThru
$hwnd = [IntPtr]::Zero
$sw = [Diagnostics.Stopwatch]::StartNew()
while ($sw.Elapsed.TotalSeconds -lt 25) {
    $p.Refresh()
    if ($p.HasExited) { throw "exited early $($p.ExitCode)" }
    $c = $p.MainWindowHandle
    if ($c -ne 0 -and $p.Responding) {
        $cr = New-Object ShotEmpty+RECT
        if ([ShotEmpty]::GetWindowRect($c, [ref]$cr)) {
            if (($cr.Right - $cr.Left) -gt 400 -and ($cr.Bottom - $cr.Top) -gt 300 -and $p.MainWindowTitle) {
                $hwnd = $c; break
            }
        }
    }
    Start-Sleep -Milliseconds 50
}
if ($hwnd -eq [IntPtr]::Zero) { throw 'no main window' }
Start-Sleep -Seconds 3

# Select Overview so the capture shows the default page, not whichever page
# the last session ended on.
[ShotEmpty]::SetForegroundWindow($hwnd) | Out-Null
Start-Sleep -Milliseconds 200
$pt = New-Object ShotEmpty+POINT
$pt.X = 100; $pt.Y = 117
[ShotEmpty]::ClientToScreen($hwnd, [ref]$pt) | Out-Null
[ShotEmpty]::SetCursorPos($pt.X, $pt.Y) | Out-Null
Start-Sleep -Milliseconds 150
[ShotEmpty]::mouse_event(0x0002, 0, 0, 0, [UIntPtr]::Zero)
Start-Sleep -Milliseconds 60
[ShotEmpty]::mouse_event(0x0004, 0, 0, 0, [UIntPtr]::Zero)
Start-Sleep -Milliseconds 500

$r = New-Object ShotEmpty+RECT
[ShotEmpty]::GetWindowRect($hwnd, [ref]$r) | Out-Null
$w = $r.Right - $r.Left; $h = $r.Bottom - $r.Top
$bmp = New-Object System.Drawing.Bitmap $w, $h
$g = [System.Drawing.Graphics]::FromImage($bmp)
$hdc = $g.GetHdc()
[ShotEmpty]::PrintWindow($hwnd, $hdc, 0) | Out-Null
$g.ReleaseHdc($hdc)
$out = "$OutDir/ui-empty.png"
$bmp.Save($out, [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()
Write-Output "saved=$out"

$p.CloseMainWindow() | Out-Null
if (-not $p.WaitForExit(10000)) { $p.Kill(); $p.WaitForExit() }
