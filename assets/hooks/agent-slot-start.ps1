$ErrorActionPreference = 'Stop'
$rawInput = [Console]::In.ReadToEnd()
$hookInput = if ($rawInput) { $rawInput | ConvertFrom-Json } else { $null }
$sessionId = if ($hookInput.session_id) { [string]$hookInput.session_id } else { 'unknown' }
$agentId = if ($hookInput.agent_id) { [string]$hookInput.agent_id } else { [guid]::NewGuid().ToString('N') }
$agentType = if ($hookInput.agent_type) { [string]$hookInput.agent_type } else { '' }
function Get-IdHash([string]$Value) {
  $sha = [Security.Cryptography.SHA256]::Create()
  try { return -join ($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($Value)) | Select-Object -First 12 | ForEach-Object { $_.ToString('x2') }) }
  finally { $sha.Dispose() }
}
$stateDir = Join-Path $env:USERPROFILE '.claude\claudex\state\worker-slots'
New-Item -ItemType Directory -Force -Path $stateDir | Out-Null
$mutex = [Threading.Mutex]::new($false,'Local\ClaudexWorkerSlotGuard')
$hasMutex = $false
try {
  $hasMutex = $mutex.WaitOne([TimeSpan]::FromSeconds(5))
  if (-not $hasMutex) { throw 'Timed out waiting for the worker-slot guard.' }
  $pending = @(Get-ChildItem -LiteralPath $stateDir -Filter 'pending-*.json' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime | Where-Object {
    try {
      $record = Get-Content -Raw -LiteralPath $_.FullName | ConvertFrom-Json
      $record.session_id -eq $sessionId -and ([string]::IsNullOrWhiteSpace($agentType) -or $record.agent_type -eq $agentType)
    } catch { $false }
  } | Select-Object -First 1)
  if (-not $pending) {
    [Console]::Error.WriteLine("SubagentStart blocked: no RAM-admitted reservation exists for $agentType in session $sessionId.")
    exit 2
  }
  $activePath = Join-Path $stateDir "active-$(Get-IdHash $agentId).json"
  $record = Get-Content -Raw -LiteralPath $pending.FullName | ConvertFrom-Json
  $record | Add-Member agent_id $agentId -Force
  $record | Add-Member started_utc ([DateTime]::UtcNow.ToString('o')) -Force
  $record | ConvertTo-Json -Compress | Set-Content -LiteralPath $activePath -NoNewline
  Remove-Item -LiteralPath $pending.FullName -Force
} finally {
  if ($hasMutex) { $mutex.ReleaseMutex() }
  $mutex.Dispose()
}
exit 0
