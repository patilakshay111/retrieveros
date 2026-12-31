#Requires -Version 5.1

<#
.SYNOPSIS
Stops the RetrieverOS Lite web dashboard and API on Windows.

.DESCRIPTION
Forcibly stops every process listening on the selected TCP ports.
Use the same ports as start-lite.ps1 and check that they belong to
RetrieverOS before running this script.

.PARAMETER ApiPort
Local port used by the API. Defaults to 8000.

.PARAMETER WebPort
Local port used by the web dashboard. Defaults to 5173.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File scripts/stop-lite.ps1

.EXAMPLE
.\scripts\stop-lite.ps1 -ApiPort 8100 -WebPort 5200
#>
param(
  [ValidateRange(1, 65535)]
  [int]$ApiPort = 8000,

  [ValidateRange(1, 65535)]
  [int]$WebPort = 5173
)

$ErrorActionPreference = 'Continue'

foreach ($port in @($WebPort, $ApiPort)) {
  $conns = Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue
  if ($null -eq $conns) {
    Write-Host "Port ${port}: nothing listening." -ForegroundColor DarkGray
    continue
  }
  $pids = $conns | Select-Object -ExpandProperty OwningProcess -Unique
  foreach ($id in $pids) {
    try {
      $proc = Get-Process -Id $id -ErrorAction Stop
      Write-Host "Stopping $($proc.ProcessName) on port $port with Stop-Process -Id $id -Force" -ForegroundColor Yellow
      Stop-Process -Id $id -Force -ErrorAction Stop
      Write-Host "Stopped PID $id." -ForegroundColor Green
    } catch {
      Write-Host "Could not stop PID $id on port ${port}: $_" -ForegroundColor Red
    }
  }
}

Write-Host "Done. Verify with: Get-NetTCPConnection -State Listen -LocalPort $WebPort,$ApiPort -ErrorAction SilentlyContinue" -ForegroundColor Cyan
