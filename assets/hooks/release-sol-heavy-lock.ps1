$rawInput = [Console]::In.ReadToEnd()
$hookInput = if ($rawInput) { $rawInput | ConvertFrom-Json } else { $null }
$agentType = if ($hookInput.agent_type) { [string]$hookInput.agent_type } else { '' }
$sessionId = if ($hookInput.session_id) { [string]$hookInput.session_id } else { '' }
if ($agentType -match '^claudex-sol-(xhigh|max)$' -and $sessionId) {
  $lockPath = Join-Path $env:USERPROFILE '.claude\claudex\state\sol-heavy.lock'
  if (Test-Path $lockPath) {
    $record = Get-Content -Raw -LiteralPath $lockPath -ErrorAction SilentlyContinue
    if ($record -match "^agent\|$([regex]::Escape($sessionId))\|") { Remove-Item -LiteralPath $lockPath -Force }
  }
}
exit 0
