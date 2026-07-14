[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path $PSScriptRoot -Parent
$testProfile = Join-Path $env:TEMP "claudex-hook-test-$([guid]::NewGuid().ToString('N'))"
$oldProfile = $env:USERPROFILE
New-Item -ItemType Directory -Force -Path $testProfile | Out-Null
try {
  $env:USERPROFILE = $testProfile
  $pre = [pscustomobject]@{session_id='session/a';tool_use_id='tool:a';tool_input=[pscustomobject]@{subagent_type='claudex-luna-low';model='luna'}} | ConvertTo-Json -Compress
  $pre | powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $repoRoot 'assets\hooks\ram-agent-guard.ps1')
  if ($LASTEXITCODE -ne 0) { throw "RAM guard exited $LASTEXITCODE" }

  $start = [pscustomobject]@{session_id='session/a';agent_id='agent/a';agent_type='claudex-luna-low'} | ConvertTo-Json -Compress
  $start | powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $repoRoot 'assets\hooks\agent-slot-start.ps1')
  if ($LASTEXITCODE -ne 0) { throw "Slot start exited $LASTEXITCODE" }
  $slotDir = Join-Path $testProfile '.claude\claudex\state\worker-slots'
  if (@(Get-ChildItem $slotDir -Filter 'active-*.json').Count -ne 1) { throw 'Pending slot was not bound to one active slot.' }

  $stop = [pscustomobject]@{session_id='session/a';agent_id='agent/a';agent_type='claudex-luna-low'} | ConvertTo-Json -Compress
  $stop | powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $repoRoot 'assets\hooks\agent-slot-stop.ps1')
  if (@(Get-ChildItem $slotDir -Filter '*.json').Count -ne 0) { throw 'Active slot was not released.' }

  $lock = Join-Path $testProfile '.claude\claudex\state\sol-heavy.lock'
  New-Item -ItemType Directory -Force -Path (Split-Path $lock) | Out-Null
  'agent|session-sol|tool-sol|2026-01-01T00:00:00Z' | Set-Content -LiteralPath $lock -NoNewline
  $wrong = [pscustomobject]@{session_id='wrong';agent_type='claudex-sol-xhigh'} | ConvertTo-Json -Compress
  $wrong | powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $repoRoot 'assets\hooks\release-sol-heavy-lock.ps1')
  if (-not (Test-Path $lock)) { throw 'A non-owner released the Sol lock.' }
  $right = [pscustomobject]@{session_id='session-sol';agent_type='claudex-sol-xhigh'} | ConvertTo-Json -Compress
  $right | powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $repoRoot 'assets\hooks\release-sol-heavy-lock.ps1')
  if (Test-Path $lock) { throw 'The matching owner did not release the Sol lock.' }

  Write-Host 'Hook lifecycle validation passed.' -ForegroundColor Green
} finally {
  $env:USERPROFILE = $oldProfile
  $resolvedTemp = [IO.Path]::GetFullPath($env:TEMP).TrimEnd('\') + '\'
  $resolvedTest = [IO.Path]::GetFullPath($testProfile)
  if ($resolvedTest.StartsWith($resolvedTemp,[StringComparison]::OrdinalIgnoreCase)) {
    Remove-Item -LiteralPath $resolvedTest -Recurse -Force -ErrorAction SilentlyContinue
  }
}
