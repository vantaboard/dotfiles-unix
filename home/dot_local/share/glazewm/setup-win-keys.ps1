# One-shot (elevated) setup so GlazeWM can use lwin like Sway Mod4:
# - DisableLockWorkstation=1 frees Win+L for focus-right
# - ACL so lock-workstation.ps1 can flip the value without UAC
$ErrorActionPreference = 'Stop'
$path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Policies\System'
if (-not (Test-Path -LiteralPath $path)) {
  New-Item -Path $path -Force | Out-Null
}
New-ItemProperty -Path $path -Name DisableLockWorkstation -Value 1 -PropertyType DWord -Force | Out-Null

$user = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
$acl = Get-Acl -Path $path
$rule = New-Object System.Security.AccessControl.RegistryAccessRule(
  $user,
  'FullControl',
  'ContainerInherit,ObjectInherit',
  'None',
  'Allow'
)
$acl.SetAccessRule($rule)
Set-Acl -Path $path -AclObject $acl

$v = (Get-ItemProperty -Path $path -Name DisableLockWorkstation).DisableLockWorkstation
Write-Output "DisableLockWorkstation=$v (ACL FullControl for $user)"
