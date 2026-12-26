#Requires -Version 5.1
# Run only on a disposable Windows CI runner, not on a developer's machine.
param(
  [Parameter(Mandatory=$true)][string]$Installer,
  [Parameter(Mandatory=$true)][string]$PreviousInstaller,
  [Parameter(Mandatory=$true)][string]$Version
)
$ErrorActionPreference = 'Stop'
$root = Join-Path $env:RUNNER_TEMP ("bakenye-installer-" + [guid]::NewGuid())
$install = Join-Path $root 'app'
$data = Join-Path $root 'user-data'
New-Item -ItemType Directory -Path $install,$data -Force | Out-Null
$sentinel = Join-Path $data 'progress.txt'
Set-Content -LiteralPath $sentinel -Value 'preserve-user-data'
function Install-Build([string]$file) {
  $arguments = "/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP- /DIR=`"$install`""
  $p = Start-Process -FilePath (Resolve-Path $file).Path -ArgumentList $arguments -Wait -PassThru
  if ($p.ExitCode -ne 0) { throw "Installer failed: $($p.ExitCode)" }
  if (-not (Test-Path (Join-Path $install 'bakenye.exe'))) { throw 'App executable missing' }
  if ((Get-Content -Raw -LiteralPath $sentinel).Trim() -ne 'preserve-user-data') { throw 'User data changed' }
}
Install-Build $PreviousInstaller
$marker = Join-Path $install 'unmanaged-test.txt'
Set-Content -LiteralPath $marker -Value 'keep'
Install-Build $Installer
if ((Get-Content -Raw -LiteralPath $marker).Trim() -ne 'keep') { throw 'Unmanaged file lost on upgrade' }
$uninstaller = Join-Path $install 'unins000.exe'
if (-not (Test-Path $uninstaller)) { throw 'Uninstaller missing' }
$p = Start-Process -FilePath $uninstaller -ArgumentList '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART' -Wait -PassThru
if ($p.ExitCode -ne 0) { throw "Uninstall failed: $($p.ExitCode)" }
if (Test-Path (Join-Path $install 'bakenye.exe')) { throw 'Executable remains after uninstall' }
if ((Get-Content -Raw -LiteralPath $sentinel).Trim() -ne 'preserve-user-data') { throw 'User data lost on uninstall' }
Write-Host "Installer upgrade and uninstall smoke test passed for $Version"
Remove-Item -LiteralPath $root -Recurse -Force
