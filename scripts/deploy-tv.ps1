<#
.SYNOPSIS
  Builds, signs, installs and launches Kick TV on a Samsung TV in Developer Mode.
.EXAMPLE
  .\scripts\deploy-tv.ps1 -Tv 192.168.0.50
.EXAMPLE
  .\scripts\deploy-tv.ps1 -Tv 192.168.0.50 -DebugPort 9230   # launch in debug mode and forward DevTools to localhost:9230
#>
param(
  [Parameter(Mandatory = $true)][string]$Tv,                  # TV IP (port 26101 is added when missing)
  [string]$CertProfile = 'KickTV_UN50DU7700',                 # Certificate Manager profile that contains the TV DUID
  [string]$TizenStudio = 'C:\tizen-studio',
  [int]$DebugPort = 0
)
$ErrorActionPreference = 'Stop'
$appId  = 'tiagokick3.NativeDiag'
$tizen  = Join-Path $TizenStudio 'tools\ide\bin\tizen.bat'
$sdb    = Join-Path $TizenStudio 'tools\sdb.exe'
$app    = Join-Path $PSScriptRoot '..\kick' | Resolve-Path
$out    = Join-Path $app '.buildResult'
if ($Tv -notmatch ':') { $Tv = "${Tv}:26101" }

function Invoke-Step($name, [scriptblock]$cmd, $mustMatch) {
  Write-Host "== $name"
  $text = (& $cmd 2>&1 | Out-String)
  if ($mustMatch -and $text -notmatch $mustMatch) { Write-Host $text; throw "$name failed" }
  $text
}

Invoke-Step 'connect' { & $sdb connect $Tv } 'connected' | Out-Null
Invoke-Step 'build'   { & $tizen build-web -- $app } 'BUILD SUCCESSFUL' | Out-Null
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
