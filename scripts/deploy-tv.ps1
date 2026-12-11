<#
.SYNOPSIS
  Builds, signs, installs and launches Kick TV on a Samsung TV in Developer Mode.
.DESCRIPTION
  Two builds share the app id (installing one replaces the other on that TV):
    -App kick         low latency with hls.js (newer TVs; tested on Tizen 9)
    -App kick-legacy  native player, 720p, no hls.js (2018-era TVs; tested on Tizen 4)
.EXAMPLE
  .\scripts\deploy-tv.ps1 -Tv 192.168.0.50
.EXAMPLE
  .\scripts\deploy-tv.ps1 -Tv 192.168.0.60 -App kick-legacy
.EXAMPLE
  .\scripts\deploy-tv.ps1 -Tv 192.168.0.50 -DebugPort 9230   # launch in debug mode and forward DevTools to localhost:9230
#>
param(
  [Parameter(Mandatory = $true)][string]$Tv,                  # TV IP (port 26101 is added when missing)
  [ValidateSet('kick', 'kick-legacy')][string]$App = 'kick',  # which build to install
  [string]$CertProfile = 'KickTV_Casa_Pais',                  # Certificate Manager profile that contains the TV DUID
  [string]$TizenStudio = 'C:\tizen-studio',
  [int]$DebugPort = 0
)
$ErrorActionPreference = 'Stop'
$appId  = 'tiagokick3.NativeDiag'
$tizen  = Join-Path $TizenStudio 'tools\ide\bin\tizen.bat'
$sdb    = Join-Path $TizenStudio 'tools\sdb.exe'
$appDir = Join-Path $PSScriptRoot "..\$App" | Resolve-Path
$out    = Join-Path $appDir '.buildResult'
if ($Tv -notmatch ':') { $Tv = "${Tv}:26101" }

function Invoke-Step($name, [scriptblock]$cmd, $mustMatch) {
  Write-Host "== $name"
  $text = (& $cmd 2>&1 | Out-String)
  if ($mustMatch -and $text -notmatch $mustMatch) { Write-Host $text; throw "$name failed" }
  $text
}

Invoke-Step 'connect' { & $sdb connect $Tv } 'connected' | Out-Null
# A TV that never received this profile's device list rejects the package with "install failed[118012]".
Invoke-Step 'permit'  { & $tizen security-profiles set-active -n $CertProfile; & $tizen install-permit -s $Tv } 'Install Permitted' | Out-Null
Invoke-Step 'build'   { & $tizen build-web -- $appDir } 'BUILD SUCCESSFUL' | Out-Null
Invoke-Step 'package' { & $tizen package -t wgt -s $CertProfile -- $out } 'Package File Location' | Out-Null
# The TV installer fails silently when the package name has spaces ("Kick Native Diagnostic.wgt").
$wgt = Get-ChildItem $out -Filter *.wgt | Where-Object Name -ne 'KickTV.wgt' | Sort-Object LastWriteTime | Select-Object -Last 1
Copy-Item $wgt.FullName (Join-Path $out 'KickTV.wgt') -Force
& $sdb -s $Tv shell 0 was_kill $appId 2>&1 | Out-Null
# After a failed install, "tizen run" silently launches the OLD version: stop here instead.
Invoke-Step 'install' { & $tizen install -s $Tv -n KickTV.wgt -- $out } 'successfully installed' | Out-Null

if ($DebugPort -gt 0) {
  $launch = Invoke-Step 'launch (debug)' { & $sdb -s $Tv shell 0 debug $appId } 'port: \d+'
  $remote = [regex]::Match($launch, 'port: (\d+)').Groups[1].Value
  & $sdb -s $Tv forward "tcp:$DebugPort" "tcp:$remote" | Out-Null
  Write-Host "DevTools: http://localhost:$DebugPort/json"
} else {
  Invoke-Step 'launch' { & $tizen run -s $Tv -p $appId } 'successfully launched' | Out-Null
}
Write-Host 'Done.'
