<#
.SYNOPSIS
  Unzips a portable RePixel zip, runs it, and checks it keeps its files in its own folder and survives an upgrade.

.DESCRIPTION
  For CI and for checking a zip by hand on Windows. It checks:
    - the zip holds exactly one folder, RePixel\, with the programs and notices and no data folder;
    - repixel-cli.exe runs (--version, commands, models status) and creates RePixel\data\ beside itself;
    - nothing new appears in the per-user folders upstream RePixel uses (%APPDATA%\repixel, %LOCALAPPDATA%\ArtCraft);
    - unzipping the same zip again over the folder, as an upgrade does, leaves the files in data\ untouched.
  The window is not opened: that needs a person looking at it.

.EXAMPLE
  pwsh packaging/windows/test-portable.ps1 -Zip dist\release\RePixel-0.3.0-windows-x64-portable.zip
#>
param([Parameter(Mandatory)] [string] $Zip)
$ErrorActionPreference = 'Stop'

$Zip = (Resolve-Path $Zip).Path
$Work = Join-Path ([IO.Path]::GetTempPath()) ("repixel-portable-" + [Guid]::NewGuid())
New-Item -ItemType Directory -Path $Work | Out-Null

function Invoke-Cli([string[]] $Arguments) {
  & (Join-Path $Folder 'repixel-cli.exe') @Arguments | Out-Host
  if ($LASTEXITCODE -ne 0) { throw "repixel-cli $($Arguments -join ' ') failed with exit code $LASTEXITCODE" }
}

$UserFolders = @((Join-Path $env:APPDATA 'repixel'), (Join-Path $env:LOCALAPPDATA 'ArtCraft'))
$Before = @{}
foreach ($path in $UserFolders) { $Before[$path] = Test-Path $path }

Write-Output "==> unzipping $(Split-Path $Zip -Leaf)"
Expand-Archive -Path $Zip -DestinationPath $Work
$top = @(Get-ChildItem -Force $Work)
if ($top.Count -ne 1 -or -not $top[0].PSIsContainer -or $top[0].Name -ne 'RePixel') {
  throw "the zip should hold one folder, RePixel; it holds: $(($top | ForEach-Object Name) -join ', ')"
}
$Folder = $top[0].FullName
foreach ($file in 'repixel.exe', 'repixel-cli.exe', 'README-portable.txt', 'NOTICE', 'LICENSE-MIT', 'LICENSE-APACHE', 'ATTRIBUTION.md') {
  if (-not (Test-Path (Join-Path $Folder $file))) { throw "$file is missing from the zip" }
}
if (Test-Path (Join-Path $Folder 'data')) { throw 'the zip contains a data folder' }
if (@(Get-ChildItem -Path $Folder -Recurse -Include *.zip).Count -gt 0) { throw 'the zip contains another zip' }

Write-Output '==> running repixel-cli from the unzipped folder'
Invoke-Cli @('--version')
Invoke-Cli @('commands')
Invoke-Cli @('models', 'status')
$Data = Join-Path $Folder 'data'
if (-not (Test-Path $Data -PathType Container)) { throw "repixel-cli did not create its data folder at $Data" }
foreach ($path in $UserFolders) {
  if ((Test-Path $path) -and -not $Before[$path]) { throw "the portable run wrote to $path" }
}

Write-Output '==> unzipping again over the folder, as an upgrade does'
$Settings = Join-Path $Data 'settings'
New-Item -ItemType Directory -Force -Path $Settings | Out-Null
$Mine = Join-Path $Settings 'settings.toml'
Set-Content -Path $Mine -Value '# the person''s own settings'
# The programs were just run: wait for any copy still running from the folder, then retry for a short while,
# since Windows' malware scan of a freshly run unsigned program can hold it open for a moment after it exits.
Get-Process | Where-Object { $_.Path -and $_.Path.StartsWith($Folder) } | Wait-Process -Timeout 60 -ErrorAction SilentlyContinue
for ($attempt = 1; ; $attempt++) {
  try { Expand-Archive -Path $Zip -DestinationPath $Work -Force; break }
  catch {
    if ($attempt -ge 10) { throw }
    Write-Output "    a file is still in use ($($_.Exception.Message.Trim())); trying again"
    Start-Sleep -Seconds 3
  }
}
if ((Get-Content -Raw $Mine).Trim() -ne '# the person''s own settings') { throw 'the upgrade replaced the person''s settings' }
Invoke-Cli @('--version')

Remove-Item -Recurse -Force $Work
Write-Output 'unzipped, ran in its own folder and upgraded in place cleanly'
