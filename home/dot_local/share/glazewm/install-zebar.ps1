# Install Zebar (GlazeWM status bar) if missing. Idempotent.
$ErrorActionPreference = 'Stop'
$Version = '3.3.1'
$MsiUrl = "https://github.com/glzr-io/zebar/releases/download/v$Version/zebar-v$Version-opt1-x64.msi"

function Find-Zebar {
  $candidates = @(
    (Join-Path $env:LOCALAPPDATA 'Programs\glzr.io\Zebar\zebar.exe'),
    (Join-Path $env:LOCALAPPDATA 'Programs\zebar\zebar.exe'),
    (Join-Path ${env:ProgramFiles} 'glzr.io\Zebar\zebar.exe'),
    (Join-Path ${env:ProgramFiles} 'zebar\zebar.exe')
  )
  foreach ($c in $candidates) {
    if (Test-Path -LiteralPath $c) { return $c }
  }
  $cmd = Get-Command zebar -ErrorAction SilentlyContinue
  if ($cmd) { return $cmd.Source }
  return $null
}

$existing = Find-Zebar
if ($existing) {
  Write-Output "install-zebar: already installed at $existing"
  exit 0
}

$tmp = Join-Path $env:TEMP "zebar-v$Version-x64.msi"
Write-Output "install-zebar: downloading $MsiUrl"
Invoke-WebRequest -Uri $MsiUrl -OutFile $tmp -UseBasicParsing
Write-Output "install-zebar: installing (per-user)..."
$p = Start-Process -FilePath 'msiexec.exe' -ArgumentList @('/i', $tmp, '/qn', 'ALLUSERS=2', 'MSIINSTALLPERUSER=1') -Wait -PassThru
if ($p.ExitCode -ne 0 -and $p.ExitCode -ne 3010) {
  throw "msiexec failed with exit $($p.ExitCode)"
}
Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue

$installed = Find-Zebar
if (-not $installed) {
  throw 'install-zebar: msiexec finished but zebar.exe was not found'
}
Write-Output "install-zebar: installed $installed"
