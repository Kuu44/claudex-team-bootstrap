$ErrorActionPreference = 'Stop'
$rawInput = [Console]::In.ReadToEnd()
$hookInput = if ($rawInput) { $rawInput | ConvertFrom-Json } else { $null }
$agentId = if ($hookInput.agent_id) { [string]$hookInput.agent_id } else { '' }
if (-not $agentId) { exit 0 }
$sha = [Security.Cryptography.SHA256]::Create()
try { $idHash = -join ($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($agentId)) | Select-Object -First 12 | ForEach-Object { $_.ToString('x2') }) }
finally { $sha.Dispose() }
$slotPath = Join-Path $env:USERPROFILE ".claude\claudex\state\worker-slots\active-$idHash.json"
$mutex = [Threading.Mutex]::new($false,'Local\ClaudexWorkerSlotGuard')
$hasMutex = $false
try {
  $hasMutex = $mutex.WaitOne([TimeSpan]::FromSeconds(5))
  if (-not $hasMutex) { throw 'Timed out waiting for the worker-slot guard.' }
  Remove-Item -LiteralPath $slotPath -Force -ErrorAction SilentlyContinue
} finally {
  if ($hasMutex) { $mutex.ReleaseMutex() }
  $mutex.Dispose()
}
exit 0
