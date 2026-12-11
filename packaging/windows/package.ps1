<#
.SYNOPSIS
  Builds the portable RePixel for Windows and zips it.

.DESCRIPTION
  Writes, in dist\release\ (or $env:DIST):
    RePixel-<version>-windows-<arch>-portable.zip

  The zip holds one folder, RePixel\, with repixel.exe, repixel-cli.exe, the notices and README-portable.txt. The
  programs are portable by default (crates/portable): they keep their settings, AI connections and downloaded models
  in RePixel\data\, which they create on first run. The zip never contains a data folder or any settings file, so
  unzipping a newer version over an older one replaces the programs and leaves the person's files alone; the script
  stops if anything would be packaged under data\.

  The programs carry the C runtime inside them (+crt-static), so nothing else has to be installed.

  Signing: when the shared Craft signing action has set CRAFT_SIGN_SCRIPT, the programs are signed with it.
  Otherwise they are left unsigned, with a warning, and Windows asks people to confirm them once
  (More info > Run anyway).

  Needs: Rust with the MSVC toolchain and the target, and the Windows SDK (its resource compiler puts the icon inside
  repixel.exe).

.EXAMPLE
  pwsh packaging/windows/package.ps1 -Arch x64
  pwsh packaging/windows/package.ps1 -Arch arm64 -SkipBuild
#>
param(
  [ValidateSet('x64', 'arm64')] [string] $Arch = 'x64',
  [switch] $SkipBuild
)
$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path

function Invoke-Native([string] $What, [scriptblock] $Block) {
  Write-Output "==> $What"
  & $Block
  if ($LASTEXITCODE -ne 0) { throw "$What failed with exit code $LASTEXITCODE" }
}

function Write-Warn([string] $Message) {
  if ($env:GITHUB_ACTIONS) { Write-Output "::warning::$Message" } else { Write-Warning $Message }
}

function Invoke-Signing([string[]] $Files) {
  if ($env:CRAFT_SIGN_SCRIPT) {
    & $env:CRAFT_SIGN_SCRIPT @Files
    if ($LASTEXITCODE -ne 0) { throw "signing failed with exit code $LASTEXITCODE" }
  } else {
    Write-Warn "unsigned: $(($Files | ForEach-Object { Split-Path $_ -Leaf }) -join ', ')"
  }
}

# The version lives in one place: [workspace.package] in the root Cargo.toml.
$Version = $null
$inPackage = $false
foreach ($line in Get-Content (Join-Path $Root 'Cargo.toml')) {
  if ($line -match '^\s*\[') { $inPackage = ($line.Trim() -eq '[workspace.package]'); continue }
  if ($inPackage -and $line -match '^\s*version\s*=\s*"([^"]+)"') { $Version = $Matches[1]; break }
}
if (-not $Version) { throw 'could not read [workspace.package] version from Cargo.toml' }

$Target = @{ x64 = 'x86_64-pc-windows-msvc'; arm64 = 'aarch64-pc-windows-msvc' }[$Arch]
$TargetDir = if ($env:CARGO_TARGET_DIR) { $env:CARGO_TARGET_DIR } else { Join-Path $Root 'target' }
$Dist = if ($env:DIST) { $env:DIST } else { Join-Path $Root 'dist\release' }
New-Item -ItemType Directory -Force -Path $Dist | Out-Null
$Name = "RePixel-$Version-windows-$Arch"
# The files are gathered outside dist\release, which holds only what is handed out. The folder inside the zip is
# always RePixel, whatever the version, so a newer zip unpacks onto an older copy.
$Stage = Join-Path $TargetDir "windows-package\$Name\RePixel"

Write-Output "RePixel $Version for Windows $Arch ($Target)"
if (-not $SkipBuild) {
  # The C runtime inside the programs; the icon and version details inside repixel.exe are required (build.rs).
  [Environment]::SetEnvironmentVariable('CARGO_TARGET_' + ($Target.ToUpper() -replace '-', '_') + '_RUSTFLAGS', '-C target-feature=+crt-static')
  $env:REPIXEL_REQUIRE_WINRES = '1'
  Invoke-Native "cargo build ($Target)" { cargo build --release --locked -p repixel -p repixel-cli --target $Target }
}
$Bin = Join-Path $TargetDir "$Target\release"

Remove-Item -Recurse -Force $Stage -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path $Stage | Out-Null
Copy-Item (Join-Path $Bin 'repixel.exe'), (Join-Path $Bin 'repixel-cli.exe') $Stage
foreach ($file in 'NOTICE', 'LICENSE-MIT', 'LICENSE-APACHE', 'ATTRIBUTION.md') {
  Copy-Item (Join-Path $Root $file) $Stage
}
Copy-Item (Join-Path $PSScriptRoot 'README-portable.txt') $Stage
Invoke-Signing @((Join-Path $Stage 'repixel.exe'), (Join-Path $Stage 'repixel-cli.exe'))

# Nothing the person owns may be in the package, or unzipping an update over their copy would replace it.
if (Test-Path (Join-Path $Stage 'data')) { throw 'the package would contain a data folder, which holds the person''s files' }

$Zip = Join-Path $Dist "$Name-portable.zip"
Remove-Item -Force $Zip -ErrorAction SilentlyContinue
# -Path on the folder itself puts RePixel\ at the top of the zip, with everything inside it.
Compress-Archive -Path $Stage -DestinationPath $Zip

# The command-line program runs where this machine can run the build.
$hostArch = if ($env:PROCESSOR_ARCHITEW6432) { $env:PROCESSOR_ARCHITEW6432 } else { $env:PROCESSOR_ARCHITECTURE }
if (($Arch -eq 'x64' -and $hostArch -eq 'AMD64') -or ($Arch -eq 'arm64' -and $hostArch -eq 'ARM64')) {
  Invoke-Native 'repixel-cli --version' { & (Join-Path $Stage 'repixel-cli.exe') --version }
}
Get-Item $Zip | Format-Table Name, Length
