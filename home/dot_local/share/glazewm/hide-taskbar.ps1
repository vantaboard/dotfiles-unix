# Auto-hide the Windows taskbar so Zebar can own the bottom edge.
# Pass -Show to restore a always-visible taskbar (GlazeWM shutdown).
param(
  [switch]$Show
)

$ErrorActionPreference = 'Stop'
$path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StuckRects3'
if (-not (Test-Path -LiteralPath $path)) {
  Write-Output 'hide-taskbar: StuckRects3 missing; skipping'
  exit 0
}

$settings = (Get-ItemProperty -LiteralPath $path -Name Settings).Settings
# Byte 8: 0x02 = visible, 0x03 = auto-hide (common StuckRects3 encoding).
$desired = if ($Show) { 0x02 } else { 0x03 }
if ($settings[8] -eq $desired) {
  Write-Output ("hide-taskbar: already {0}" -f ($(if ($Show) { 'shown' } else { 'hidden' })))
  exit 0
}

$settings[8] = $desired
Set-ItemProperty -LiteralPath $path -Name Settings -Value $settings

# Win11 also tracks auto-hide under Advanced in some builds.
$adv = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
if (Test-Path -LiteralPath $adv) {
  New-ItemProperty -LiteralPath $adv -Name TaskbarAutoHideInTabletMode -PropertyType DWord -Value ($(if ($Show) { 0 } else { 1 })) -Force | Out-Null
}

# Refresh without a full explorer restart when possible.
Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class TaskbarRefresh {
  [DllImport("user32.dll", SetLastError=true, CharSet=CharSet.Auto)]
  public static extern IntPtr FindWindow(string lpClassName, string lpWindowName);
  [DllImport("user32.dll", SetLastError=true)]
  public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
  [DllImport("shell32.dll", SetLastError=true)]
  public static extern IntPtr SHAppBarMessage(uint dwMessage, ref APPBARDATA pData);
  [StructLayout(LayoutKind.Sequential)]
  public struct APPBARDATA {
    public uint cbSize;
    public IntPtr hWnd;
    public uint uCallbackMessage;
    public uint uEdge;
    public RECT rc;
    public int lParam;
  }
  [StructLayout(LayoutKind.Sequential)]
  public struct RECT {
    public int left, top, right, bottom;
  }
  public const uint ABM_SETSTATE = 0x0000000A;
  public const int ABS_AUTOHIDE = 0x0000001;
  public const int ABS_ALWAYSONTOP = 0x0000002;
  public static void Apply(bool hide) {
    var abd = new APPBARDATA();
    abd.cbSize = (uint)Marshal.SizeOf(typeof(APPBARDATA));
    abd.hWnd = FindWindow("Shell_TrayWnd", null);
    abd.lParam = hide ? ABS_AUTOHIDE : ABS_ALWAYSONTOP;
    SHAppBarMessage(ABM_SETSTATE, ref abd);
  }
}
"@

[TaskbarRefresh]::Apply(-not $Show)
Write-Output ("hide-taskbar: {0}" -f ($(if ($Show) { 'shown' } else { 'auto-hide' })))
