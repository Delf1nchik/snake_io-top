param(
  [ValidateSet("start", "stop", "status")]
  [string]$Action = "start"
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$data = Join-Path $root ".pgdata"
$bin = "C:\Program Files\PostgreSQL\17\bin"
$pg = Join-Path $bin "pg_ctl.exe"
$probe = Join-Path $bin "pg_isready.exe"
if (!(Test-Path "$data/PG_VERSION")) { throw "Missing cluster: $data" }

& $pg -D $data status
$status = $LASTEXITCODE
if ($status -notin @(0, 3)) { throw "pg_ctl status failed ($status)" }

if ($Action -eq "stop") {
  if ($status -eq 0) {
    & $pg -D $data -w stop
    if ($LASTEXITCODE -ne 0) { throw "pg_ctl stop failed" }
  }
  exit 0
}

function Get-SnakeDatabaseReadiness {
  & $probe -h 127.0.0.1 -p 5434 -U snake -d snake_io_development -t 3 | Out-Host
  return $LASTEXITCODE
}

$ready = Get-SnakeDatabaseReadiness
if ($status -eq 0 -and $ready -eq 0) { exit 0 }
if ($Action -eq "status") { exit 1 }
if ($status -eq 0) { throw "Cluster already running. Check recovery and logs before retrying." }
if ($ready -ne 2) { throw "Port 5434 is occupied or readiness check failed." }

# Отдельный журнал вне PGDATA не мешает синхронизации файлов при восстановлении.
$logs = Join-Path $root "backend/log"
New-Item -ItemType Directory -Force -Path $logs | Out-Null
$log = Join-Path $logs ("postgres-{0}-{1}.log" -f (Get-Date -Format "yyyyMMdd-HHmmss"), $PID)
Write-Host "Log: $log"
& $pg -D $data -l $log -t 90 -w start
if ($LASTEXITCODE -ne 0) {
  if (Test-Path $log) { Get-Content -LiteralPath $log -Tail 20 }
  throw "Startup failed or timed out. Check status and $log"
}
if ((Get-SnakeDatabaseReadiness) -ne 0) { throw "Port 5434 is not ready. Check $log" }
