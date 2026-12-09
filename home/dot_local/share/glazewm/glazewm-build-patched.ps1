# Build GlazeWM from the pinned #1481 scratchpad/accordion tip plus the two
# late #1480 accordion fixes (DPI clear + restack flicker).
#
# Base: turutupa/glazewm @ b17924a525822236147e6df57bfb49616d35b9b8
# Patch: %USERPROFILE%\.local\share\patches\glazewm-1480-late-fixes.patch
#        (also looked up next to this script under share\patches)
#
# Installs to %LOCALAPPDATA%\Programs\glazewm\ without ui_access (no
# Program Files signing). Rollback: remove that folder, or
#   winget install glzr-io.glazewm
# for the stock release.
#
# Usage:
#   .\glazewm-build-patched.ps1
#   .\glazewm-build-patched.ps1 -Bootstrap   # install Git, Rust, VS Build Tools
param(
  [switch]$Bootstrap
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$PinnedCommit = 'b17924a525822236147e6df57bfb49616d35b9b8'
$PinnedTag = 'dotfiles-glazewm-1481-b17924a'
$UpstreamUrl = 'https://github.com/glzr-io/glazewm.git'
$VersionNumber = '3.10.1'
# First nightly that built this tip on this machine. Bump when cargo fails
# with a toolchain/date error after a rustup update.
$PinnedNightly = 'nightly-2026-04-08'
$RustTarget = 'x86_64-pc-windows-msvc'

$SrcDir = Join-Path $env:LOCALAPPDATA 'glazewm-src'
$InstallDir = Join-Path $env:LOCALAPPDATA 'Programs\glazewm'
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path

function Write-Step([string]$Message) {
  Write-Host "==> $Message"
}

function Die([string]$Message) {
  Write-Error "glazewm-build-patched: $Message"
  exit 1
}

function Refresh-Path {
  $machine = [Environment]::GetEnvironmentVariable('Path', 'Machine')
  $user = [Environment]::GetEnvironmentVariable('Path', 'User')
  $env:Path = @($machine, $user) -join ';'
}

function Find-Patch {
  $candidates = @(
    (Join-Path $ScriptDir '..\patches\glazewm-1480-late-fixes.patch'),
    (Join-Path $env:USERPROFILE '.local\share\patches\glazewm-1480-late-fixes.patch'),
    (Join-Path $env:USERPROFILE '.local\share\glazewm\..\patches\glazewm-1480-late-fixes.patch')
  )
  foreach ($c in $candidates) {
    $full = [System.IO.Path]::GetFullPath($c)
    if (Test-Path -LiteralPath $full) {
      return $full
    }
  }
  Die @"
missing patch glazewm-1480-late-fixes.patch
Looked in:
  $($candidates -join "`n  ")
Run chezmoi apply with the glazewm feature enabled, or copy the patch next to this script.
"@
}

function Find-VcVars64 {
  $candidates = @()
  $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
  if (Test-Path -LiteralPath $vswhere) {
    $installPath = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath 2>$null
    if ($installPath) {
      $candidates += (Join-Path $installPath 'VC\Auxiliary\Build\vcvars64.bat')
    }
    # Incomplete installs leave vswhere empty but the files on disk.
    $all = & $vswhere -products * -property installationPath 2>$null
    foreach ($p in @($all)) {
      if ($p) { $candidates += (Join-Path $p 'VC\Auxiliary\Build\vcvars64.bat') }
    }
  }
  $candidates += (Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat')
  $candidates += (Join-Path $env:ProgramFiles 'Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat')
  foreach ($c in $candidates) {
    if ($c -and (Test-Path -LiteralPath $c)) { return $c }
  }
  return $null
}

function Test-MsvcLinker {
  if (Get-Command link.exe -ErrorAction SilentlyContinue) {
    return $true
  }
  return [bool](Find-VcVars64)
}

function Import-VcVars {
  if (Get-Command link.exe -ErrorAction SilentlyContinue) {
    return
  }
  $vars = Find-VcVars64
  if (-not $vars) {
    Die 'MSVC Build Tools not found (no vcvars64.bat)'
  }
  Write-Step "import MSVC env from $vars"
  $cmd = "`"$vars`" >nul && set"
  $lines = & cmd.exe /c $cmd
  foreach ($line in $lines) {
    if ($line -match '^(.*?)=(.*)$') {
      Set-Item -Path "Env:$($Matches[1])" -Value $Matches[2]
    }
  }
}

function Ensure-Winget {
  if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    Die 'winget is required for -Bootstrap (App Installer / winget missing)'
  }
}

function Install-Toolchain {
  Ensure-Winget
  Write-Step 'bootstrap: Git.Git'
  winget install --id Git.Git -e --accept-source-agreements --accept-package-agreements --disable-interactivity
  Write-Step 'bootstrap: Rustlang.Rustup'
  winget install --id Rustlang.Rustup -e --accept-source-agreements --accept-package-agreements --disable-interactivity
  # Minimal MSVC + Windows SDK only. Do NOT pass --includeRecommended: that
  # pulls VC++ redistributables and fails hard when an older x86 Additional
  # Runtime's Package Cache MSI is missing (ERROR_INSTALL_SOURCE_ABSENT).
  Write-Step 'bootstrap: Visual Studio 2022 Build Tools (MSVC + Win11 SDK) — admin prompt, several GB'
  $bt = Join-Path $env:TEMP 'vs_BuildTools.exe'
  if (-not (Test-Path -LiteralPath $bt)) {
    Invoke-WebRequest -Uri 'https://aka.ms/vs/17/release/vs_BuildTools.exe' -OutFile $bt
  }
  $args = @(
    '--passive', '--wait', '--norestart',
    '--add', 'Microsoft.VisualStudio.Component.VC.Tools.x86.x64',
    '--add', 'Microsoft.VisualStudio.Component.Windows11SDK.22621'
  )
  $p = Start-Process -FilePath $bt -ArgumentList $args -Verb RunAs -PassThru -Wait
  if ($p.ExitCode -ne 0 -and $null -ne $p.ExitCode) {
    Write-Host "WARN: Build Tools installer exit $($p.ExitCode); continuing if MSVC is present"
  }
  Refresh-Path
}

function Ensure-Preflight {
  Refresh-Path
  if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    Die @"
git not found. Install with:
  winget install Git.Git
Or re-run with -Bootstrap.
"@
  }
  if (-not (Get-Command rustup -ErrorAction SilentlyContinue)) {
    Die @"
rustup not found. Install with:
  winget install Rustlang.Rustup
Or re-run with -Bootstrap.
"@
  }
  if (-not (Get-Command cargo -ErrorAction SilentlyContinue)) {
    Die 'cargo not found after rustup install; open a new shell and retry'
  }
  if (-not (Test-MsvcLinker)) {
    Die @"
MSVC linker / VC Tools not found. Re-run with -Bootstrap (installs MSVC + Win11 SDK only; skips redistributables).
Or install manually:
  vs_BuildTools.exe --passive --wait --add Microsoft.VisualStudio.Component.VC.Tools.x86.x64 --add Microsoft.VisualStudio.Component.Windows11SDK.22621
"@
  }
}

function Ensure-RustToolchain {
  Write-Step "rust toolchain $PinnedNightly ($RustTarget)"
  rustup toolchain install $PinnedNightly --profile minimal
  rustup target add --toolchain $PinnedNightly $RustTarget
}

function Ensure-Source {
  Write-Step "source $PinnedCommit at $SrcDir"
  if (-not (Test-Path -LiteralPath (Join-Path $SrcDir '.git'))) {
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $SrcDir) | Out-Null
    git clone --filter=blob:none $UpstreamUrl $SrcDir
  }
  Push-Location $SrcDir
  try {
    git remote set-url origin $UpstreamUrl
    git fetch --force origin "pull/1481/head:refs/remotes/origin/pr-1481"
    git fetch --force origin $PinnedCommit
    git checkout -f $PinnedCommit
    git clean -fdx
    if (-not (git tag -l $PinnedTag)) {
      git tag -f $PinnedTag $PinnedCommit
    }
    $head = (git rev-parse HEAD).Trim()
    if ($head -ne $PinnedCommit) {
      Die "checked out $head, expected $PinnedCommit"
    }
  } finally {
    Pop-Location
  }
}

function Apply-Patch([string]$PatchPath) {
  Write-Step "apply $($PatchPath)"
  Push-Location $SrcDir
  try {
    git apply --check $PatchPath
    git apply $PatchPath
    git -c user.name=local -c user.email=local@localhost commit -qam 'Apply glazewm-1480-late-fixes (DPI + accordion restack)'
  } finally {
    Pop-Location
  }
}

function Build-Release {
  Write-Step "cargo build --release ($VersionNumber, no ui_access)"
  Import-VcVars
  Push-Location $SrcDir
  try {
    $env:VERSION_NUMBER = $VersionNumber
    # default-members are only wm + wm-cli; watcher is a separate package.
    & cargo "+$PinnedNightly" build --locked --release --target $RustTarget `
      -p wm -p wm-cli -p wm-watcher
    if ($LASTEXITCODE -ne 0) {
      Die "cargo build failed with exit $LASTEXITCODE"
    }
  } finally {
    Pop-Location
  }
}

function Stop-GlazeWm {
  Write-Step 'stop running GlazeWM'
  Get-Process -Name 'glazewm','glazewm-watcher','glazewm-cli' -ErrorAction SilentlyContinue |
    Stop-Process -Force -ErrorAction SilentlyContinue
  Start-Sleep -Milliseconds 500
}

function Install-Binaries {
  $release = Join-Path $SrcDir "target\$RustTarget\release"
  $wm = Join-Path $release 'glazewm.exe'
  $cli = Join-Path $release 'glazewm-cli.exe'
  $watcher = Join-Path $release 'glazewm-watcher.exe'
  foreach ($p in @($wm, $cli, $watcher)) {
    if (-not (Test-Path -LiteralPath $p)) {
      Die "missing build output: $p"
    }
  }

  Write-Step "install → $InstallDir"
  New-Item -ItemType Directory -Force -Path (Join-Path $InstallDir 'cli') | Out-Null
  Copy-Item -Force $wm (Join-Path $InstallDir 'glazewm.exe')
  Copy-Item -Force $watcher (Join-Path $InstallDir 'glazewm-watcher.exe')
  Copy-Item -Force $cli (Join-Path $InstallDir 'cli\glazewm.exe')

  $cliDir = Join-Path $InstallDir 'cli'
  $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
  if (-not $userPath) { $userPath = '' }
  $parts = $userPath -split ';' | Where-Object { $_ -and $_.Trim() -ne '' }
  if ($parts -notcontains $cliDir) {
    Write-Step "add $cliDir to user PATH"
    [Environment]::SetEnvironmentVariable('Path', (($parts + $cliDir) -join ';'), 'User')
    Refresh-Path
    if ($env:Path -notlike "*$cliDir*") {
      $env:Path = "$cliDir;$env:Path"
    }
  }
}

function Start-And-Verify {
  Write-Step 'start GlazeWM'
  $exe = Join-Path $InstallDir 'glazewm.exe'
  $config = Join-Path $env:USERPROFILE '.glzr\glazewm\config.yaml'
  $args = @('start')
  if (Test-Path -LiteralPath $config) {
    $args = @('start', "--config=$config")
  }
  Start-Process -FilePath $exe -ArgumentList $args -WorkingDirectory $InstallDir

  $cli = Join-Path $InstallDir 'cli\glazewm.exe'
  $ok = $false
  for ($i = 0; $i -lt 50; $i++) {
    try {
      & $cli query monitors 1>$null 2>$null
      if ($LASTEXITCODE -eq 0) {
        $ok = $true
        break
      }
    } catch {
      # still starting
    }
    Start-Sleep -Milliseconds 200
  }
  if (-not $ok) {
    Die 'GlazeWM did not answer `glazewm query monitors` after install'
  }
  & $cli query monitors
}

# --- main ---
$patch = Find-Patch
if ($Bootstrap) {
  Install-Toolchain
}
Ensure-Preflight
Ensure-RustToolchain
Ensure-Source
Apply-Patch $patch
Stop-GlazeWm
Build-Release
Install-Binaries
Start-And-Verify

Write-Host ''
Write-Host "glazewm-build-patched: installed $VersionNumber from $PinnedCommit + late #1480 fixes"
Write-Host "Install dir: $InstallDir"
Write-Host 'Rollback: Remove-Item -Recurse -Force "$env:LOCALAPPDATA\Programs\glazewm"'
Write-Host '       or: winget install glzr-io.glazewm'
Write-Host 'Enable start-at-login from the GlazeWM tray menu if you want it.'
