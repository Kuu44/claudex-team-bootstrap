$ErrorActionPreference = 'Stop'
$rawInput = [Console]::In.ReadToEnd()
$hookInput = if ($rawInput) { $rawInput | ConvertFrom-Json } else { $null }
$sessionId = if ($hookInput.session_id) { [string]$hookInput.session_id } else { '' }
if (-not $sessionId) { exit 0 }
$stateRoot = Join-Path $env:USERPROFILE '.claude\claudex\state'
$stateDir = Join-Path $stateRoot 'worker-slots'
$mutex = [Threading.Mutex]::new($false,'Local\ClaudexWorkerSlotGuard')
$hasMutex = $false
try {
  $hasMutex = $mutex.WaitOne([TimeSpan]::FromSeconds(5))
  if (-not $hasMutex) { throw 'Timed out waiting for the worker-slot guard.' }
  if (Test-Path $stateDir) {
    foreach ($slot in @(Get-ChildItem -LiteralPath $stateDir -Filter '*.json' -ErrorAction SilentlyContinue)) {
      try {
        $record = Get-Content -Raw -LiteralPath $slot.FullName | ConvertFrom-Json
        if ($record.session_id -eq $sessionId) { Remove-Item -LiteralPath $slot.FullName -Force }
      } catch { }
    }
  }
} finally {
  if ($hasMutex) { $mutex.ReleaseMutex() }
  $mutex.Dispose()
}
$lockPath = Join-Path $stateRoot 'sol-heavy.lock'
if (Test-Path $lockPath) {
  $record = Get-Content -Raw -LiteralPath $lockPath -ErrorAction SilentlyContinue
  if ($record -match "^agent\|$([regex]::Escape($sessionId))\|") { Remove-Item -LiteralPath $lockPath -Force }
}
exit 0
