param(
  [ValidateSet("start", "stop", "status")]
  [string]$Action = "start"
)

$root = Split-Path -Parent $PSScriptRoot
$data = Join-Path $root ".pgdata"
$pg = "C:\Program Files\PostgreSQL\17\bin\pg_ctl.exe"
& $pg -D $data -l (Join-Path $data "server.log") $Action
