[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path $PSScriptRoot -Parent
$module = Import-Module (Join-Path $repoRoot 'scripts\ClaudexBootstrap.psm1') -Force -PassThru
$bootstrap = Get-Content -Raw (Join-Path $repoRoot 'config\bootstrap.json') | ConvertFrom-Json
$catalog = @(
  [pscustomobject]@{id='gpt-5.6-terra';owned_by='unknown'},
  [pscustomobject]@{id='claude-sonnet-5';owned_by='unknown'}
)
$targets = & $module { param($models,$config) Get-ModelTargets -Models $models -BootstrapConfig $config } $catalog $bootstrap
if ($targets['terra'] -ne 'gpt-5.6-terra') { throw 'Terra was not selected.' }
if ($targets.ContainsKey('luna') -or $targets.ContainsKey('sol')) { throw 'An absent optional Codex family was invented.' }
if ($targets['sonnet'] -ne 'claude-sonnet-5') { throw 'Claude Sonnet was not selected.' }

$configPath = Join-Path $env:TEMP "claudex-model-test-$([guid]::NewGuid().ToString('N')).yaml"
try {
  $context = [pscustomobject]@{Port=8317;AuthDir='C:\safe\auth';ProxyKey='local-test-key';ConfigPath=$configPath}
  & $module { param($ctx,$selected) Write-ProxyConfig -Context $ctx -Targets $selected -AnthropicApiKey 'anthropic-test-key' } $context $targets
  $yaml = Get-Content -Raw $configPath
  if ($yaml -notmatch 'alias:\s*["'']codex--terra["'']') { throw 'Terra alias is missing from generated config.' }
  if ($yaml -match "codex--luna|codex--sol|name:\s*''") { throw 'Generated config contains an absent/null model alias.' }
  Write-Host 'Model discovery validation passed.' -ForegroundColor Green
} finally {
  Remove-Item -LiteralPath $configPath -Force -ErrorAction SilentlyContinue
}
