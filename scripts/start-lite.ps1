#Requires -Version 5.1

<#
.SYNOPSIS
Starts the RetrieverOS Lite API and web dashboard on Windows.

.DESCRIPTION
Checks Python 3.11 or newer, Node.js, npm and both TCP ports before
opening two PowerShell windows. If a port is busy, the script shows
its owner and exits without stopping any processes.

.PARAMETER ApiPort
Local port for the API. Defaults to 8000.

.PARAMETER WebPort
Local port for the web dashboard. Defaults to 5173.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File scripts/start-lite.ps1

.EXAMPLE
.\scripts\start-lite.ps1 -ApiPort 8100 -WebPort 5200
#>
param(
  [ValidateRange(1, 65535)]
  [int]$ApiPort = 8000,

  [ValidateRange(1, 65535)]
  [int]$WebPort = 5173
)

$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root

function Get-ToolVersion($Name, [string[]]$Arguments, $Hint) {
  try {
    $version = & $Name @Arguments 2>$null
  } catch {
    $version = $null
  }
  if (-not $version -or $LASTEXITCODE -ne 0) {
    Write-Host "Could not run '$Name $Arguments'. $Hint" -ForegroundColor Red
    exit 1
  }
  return $version
}

function Test-PortFree($Port) {
  $owners = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue |
    Select-Object -ExpandProperty OwningProcess -Unique
  foreach ($id in $owners) {
    $proc = Get-Process -Id $id -ErrorAction SilentlyContinue
    $name = if ($proc) { $proc.ProcessName } else { 'an unknown process' }
    Write-Host "Port $Port is already in use by $name (PID $id)." -ForegroundColor Yellow
    Write-Host "If safe to stop it, run Stop-Process -Id $id -Force" -ForegroundColor Yellow
  }
  return ($null -eq $owners)
}

if ($ApiPort -eq $WebPort) {
  Write-Host 'Choose different ports for -ApiPort and -WebPort.' -ForegroundColor Red
  exit 1
}

$pythonVersion = Get-ToolVersion python '--version' 'Install Python 3.11 or newer and add python to PATH.'
if ($pythonVersion -notmatch '^Python (\d+\.\d+)\b' -or [version]$Matches[1] -lt [version]'3.11') {
  Write-Host "Found $pythonVersion. Install Python 3.11 or newer and check 'python --version'." -ForegroundColor Red
  exit 1
}
$null = Get-ToolVersion node '--version' 'Install Node.js and add node to PATH.'
$null = Get-ToolVersion npm @('--prefix', 'web', '--version') 'Install npm with Node.js and add npm to PATH.'

$apiFree = Test-PortFree $ApiPort
$webFree = Test-PortFree $WebPort
if (-not ($apiFree -and $webFree)) {
  Write-Host 'Free the busy ports or choose others with -ApiPort and -WebPort, then try again.' -ForegroundColor Yellow
  exit 1
}

if (-not (Test-Path '.env')) {
  Write-Host "No .env found. Copying from .env.lite.example (or .env.example)..." -ForegroundColor Cyan
  if (Test-Path '.env.lite.example') { Copy-Item '.env.lite.example' '.env' }
  elseif (Test-Path '.env.example') { Copy-Item '.env.example' '.env' }
  Write-Host "Created .env - edit it to add your provider key, then re-run this script." -ForegroundColor Yellow
}

# Start API in a new window (Ctrl+C to stop)
$apiUrl = "http://localhost:$ApiPort"
Write-Host "Starting API on $apiUrl ..." -ForegroundColor Green
Start-Process powershell -ArgumentList @(
  '-NoExit', '-Command',
  "`$env:PYTHONPATH='src'; python -m uvicorn rag_pipeline.api:app --host 127.0.0.1 --port $ApiPort --reload"
) -WorkingDirectory $Root

# Start Web in a new window (Ctrl+C to stop)
$webUrl = "http://localhost:$WebPort"
# Keep the default dev proxy unless the API is running on a custom port.
$apiBaseUrl = if ($ApiPort -eq 8000) { '' } else { $apiUrl }
Write-Host "Starting Web on $webUrl ..." -ForegroundColor Green
Start-Process powershell -ArgumentList @(
  '-NoExit', '-Command',
  "`$env:VITE_AUTH_MODE='none'; `$env:VITE_API_BASE_URL='$apiBaseUrl'; npm --prefix web run dev -- --host 127.0.0.1 --port $WebPort"
) -WorkingDirectory $Root

Write-Host ''
Write-Host "Done. Open $webUrl (API docs: $apiUrl/docs)" -ForegroundColor Green
Write-Host "To stop: press Ctrl+C in each window, or run .\scripts\stop-lite.ps1 -ApiPort $ApiPort -WebPort $WebPort" -ForegroundColor Cyan
