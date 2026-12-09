# Lock the workstation while DisableLockWorkstation=1 (so GlazeWM can bind
# lwin+l for focus-right). Flip the policy off briefly, lock, then restore.
$ErrorActionPreference = 'Stop'
$path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Policies\System'
if (-not (Test-Path -LiteralPath $path)) {
  New-Item -Path $path -Force | Out-Null
}
Set-ItemProperty -Path $path -Name DisableLockWorkstation -Value 0 -Type DWord
try {
  rundll32.exe user32.dll,LockWorkStation
  Start-Sleep -Milliseconds 500
} finally {
  Set-ItemProperty -Path $path -Name DisableLockWorkstation -Value 1 -Type DWord
}
