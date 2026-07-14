[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path $PSScriptRoot -Parent
$testRoot = Join-Path $env:TEMP "claudex-settings-test-$([guid]::NewGuid().ToString('N'))"
New-Item -ItemType Directory -Force -Path (Join-Path $testRoot 'hooks'),(Join-Path $testRoot 'backup') | Out-Null
try {
  $settingsPath = Join-Path $testRoot 'settings.json'
  $sessionStart = @([pscustomobject]@{matcher='startup';hooks=@([pscustomobject]@{type='command';command='bash "$HOME/.claude/hooks/gsd-check-update.js"';timeout=10})})
  [pscustomobject]@{
    env=[pscustomobject]@{KEEP_ME='yes'}
    hooks=[pscustomobject]@{
      SessionStart=$sessionStart
      PreToolUse=@([pscustomobject]@{matcher='Bash';hooks=@([pscustomobject]@{type='command';command='existing-hook';timeout=5})})
    }
  } | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $settingsPath -Encoding UTF8
  $before = (Get-Content -Raw $settingsPath | ConvertFrom-Json).hooks.SessionStart | ConvertTo-Json -Depth 20 -Compress
  $paths = [pscustomobject]@{Settings=$settingsPath;Hooks=(Join-Path $testRoot 'hooks')}
  $module = Import-Module (Join-Path $repoRoot 'scripts\ClaudexBootstrap.psm1') -Force -PassThru
  & $module { param($p,$b) Merge-ClaudeSettings -Paths $p -BackupRoot $b } $paths (Join-Path $testRoot 'backup') | Out-Null
  $merged = Get-Content -Raw $settingsPath | ConvertFrom-Json
  $after = $merged.hooks.SessionStart | ConvertTo-Json -Depth 20 -Compress
  if ($before -ne $after) { throw 'SessionStart changed during the settings merge test.' }
  if (-not (@($merged.hooks.PreToolUse | ForEach-Object { $_.hooks.command }) -contains 'existing-hook')) { throw 'An unrelated PreToolUse hook was lost.' }
  if ($merged.env.KEEP_ME -ne 'yes') { throw 'An unrelated environment setting was lost.' }
  Write-Host 'Settings merge validation passed.' -ForegroundColor Green
} finally {
  $resolvedTemp = [IO.Path]::GetFullPath($env:TEMP).TrimEnd('\') + '\'
  $resolvedTest = [IO.Path]::GetFullPath($testRoot)
  if ($resolvedTest.StartsWith($resolvedTemp,[StringComparison]::OrdinalIgnoreCase)) {
    Remove-Item -LiteralPath $resolvedTest -Recurse -Force -ErrorAction SilentlyContinue
  }
}
