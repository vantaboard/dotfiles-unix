# Keep ASUS ArmouryCrateKeyControl's empty "MainWindow" off the taskbar.
# The process stays running so Fn/Aura hotkeys still work.
$ErrorActionPreference = 'Stop'

Add-Type @"
using System;
using System.Text;
using System.Runtime.InteropServices;

public static class TaskbarHide {
  public delegate bool EnumProc(IntPtr hWnd, IntPtr lParam);

  [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc cb, IntPtr lParam);
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint pid);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)]
  public static extern int GetWindowText(IntPtr hWnd, StringBuilder text, int maxCount);
  [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr hWnd, int index);
  [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr hWnd, int index, int value);
  [DllImport("user32.dll")] public static extern bool SetWindowPos(
    IntPtr hWnd, IntPtr hWndInsertAfter, int X, int Y, int cx, int cy, uint uFlags);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);

  const int GWL_EXSTYLE = -20;
  const int WS_EX_APPWINDOW = 0x00040000;
  const int WS_EX_TOOLWINDOW = 0x00000080;
  const uint SWP_NOSIZE = 0x0001;
  const uint SWP_NOMOVE = 0x0002;
  const uint SWP_NOZORDER = 0x0004;
  const uint SWP_NOACTIVATE = 0x0010;
  const uint SWP_FRAMECHANGED = 0x0020;
  const int SW_HIDE = 0;

  public static void HideFromTaskbar(IntPtr hWnd) {
    int ex = GetWindowLong(hWnd, GWL_EXSTYLE);
    ex = (ex & ~WS_EX_APPWINDOW) | WS_EX_TOOLWINDOW;
    SetWindowLong(hWnd, GWL_EXSTYLE, ex);
    SetWindowPos(hWnd, IntPtr.Zero, 0, 0, 0, 0,
      SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED);
    // Empty host window; hide so it cannot reclaim a taskbar slot later.
    ShowWindow(hWnd, SW_HIDE);
  }
}
"@

$targetPids = @(
  Get-Process -Name 'ArmouryCrateKeyControl' -ErrorAction SilentlyContinue |
    Select-Object -ExpandProperty Id
)
if (-not $targetPids) { exit 0 }

$script:count = 0
[void][TaskbarHide]::EnumWindows({
  param($hWnd, $lParam)
  $procId = 0
  [void][TaskbarHide]::GetWindowThreadProcessId($hWnd, [ref]$procId)
  if ($targetPids -notcontains $procId) { return $true }

  $title = New-Object System.Text.StringBuilder 256
  [void][TaskbarHide]::GetWindowText($hWnd, $title, 256)
  if ($title.ToString() -ne 'MainWindow') { return $true }

  [TaskbarHide]::HideFromTaskbar($hWnd)
  $script:count++
  return $true
}, [IntPtr]::Zero)

# Retry briefly — Armoury often recreates the window a moment after login.
if ($script:count -eq 0) {
  Start-Sleep -Milliseconds 1500
  [void][TaskbarHide]::EnumWindows({
    param($hWnd, $lParam)
    $procId = 0
    [void][TaskbarHide]::GetWindowThreadProcessId($hWnd, [ref]$procId)
    if ($targetPids -notcontains $procId) { return $true }
    $title = New-Object System.Text.StringBuilder 256
    [void][TaskbarHide]::GetWindowText($hWnd, $title, 256)
    if ($title.ToString() -ne 'MainWindow') { return $true }
    [TaskbarHide]::HideFromTaskbar($hWnd)
    return $true
  }, [IntPtr]::Zero)
}
