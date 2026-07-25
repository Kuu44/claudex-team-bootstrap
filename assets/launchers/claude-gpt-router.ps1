$ErrorActionPreference = 'Stop'
$Model = if ($env:CLAUDEX_DEFAULT_MODEL) { $env:CLAUDEX_DEFAULT_MODEL } else { 'codex--terra' }
$Effort = if ($env:CLAUDEX_DEFAULT_EFFORT) { $env:CLAUDEX_DEFAULT_EFFORT } else { 'medium' }
$ClaudeArgs = @()
for ($index = 0; $index -lt $args.Count; $index++) {
  $argument = [string]$args[$index]
  if ($argument -ieq '-Model') {
    if ($index + 1 -ge $args.Count) { throw '-Model requires a value.' }
    $Model = [string]$args[++$index]
    continue
  }
  if ($argument -ieq '-Effort') {
    if ($index + 1 -ge $args.Count) { throw '-Effort requires a value.' }
    $Effort = [string]$args[++$index]
    continue
  }
  $ClaudeArgs += $argument
}

if ([string]::IsNullOrWhiteSpace($Model)) { throw 'Model cannot be empty.' }
if ($Effort -notin @('low','medium','high','xhigh','max')) { throw "Unsupported effort '$Effort'." }

$installRoot = Join-Path $env:USERPROFILE '.claude\claudex'
$statePath = Join-Path $installRoot 'state.json'
$capabilitiesPath = Join-Path $installRoot 'verified-capabilities.json'
if (-not (Test-Path $statePath)) { throw "Claudex state was not found at $statePath. Run setup.cmd first." }
if (-not (Test-Path $capabilitiesPath)) { throw "Verified capabilities were not found at $capabilitiesPath. Run setup.cmd first." }

$state = Get-Content -Raw -LiteralPath $statePath | ConvertFrom-Json
$proxyPath = [string]$state.proxyPath
$configPath = [string]$state.configPath
$claudePath = [string]$state.claudePath
$port = [int]$state.port
foreach ($required in @($proxyPath,$configPath,$claudePath)) {
  if (-not $required -or -not (Test-Path $required)) { throw "Required installed file was not found: $required" }
}

$capabilities = Get-Content -Raw -LiteralPath $capabilitiesPath | ConvertFrom-Json
if ($capabilities.model_aliases.PSObject.Properties[$Model]) { $Model = [string]$capabilities.model_aliases.$Model }
$modelCapability = $capabilities.models.PSObject.Properties[$Model]
if (-not $modelCapability) { throw "Model '$Model' has no real-request-verified provider-qualified entry." }
$allowedEfforts = @($modelCapability.Value.efforts)
if ($Effort -notin $allowedEfforts) { throw "Effort '$Effort' is not real-request verified for '$Model'. Verified efforts: $($allowedEfforts -join ', ')." }
$ProxyModel = [string]$modelCapability.Value.exact_model_id
if (-not $ProxyModel) { throw "Model '$Model' has no exact proxy model ID." }

$proxyKeyMatch = Select-String -Path $configPath -Pattern '^\s*-\s*["'']?([^"''\s]+)["'']?\s*$' | Select-Object -First 1
$proxyKey = if ($proxyKeyMatch) { [string]$proxyKeyMatch.Matches[0].Groups[1].Value } else { '' }
if (-not $proxyKey) { throw 'No local proxy API key was found in the owned config.' }

$listener = Get-NetTCPConnection -LocalAddress 127.0.0.1 -LocalPort $port -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
if ($listener) {
  $owner = Get-Process -Id $listener.OwningProcess -ErrorAction SilentlyContinue
  if (-not $owner -or [IO.Path]::GetFullPath($owner.Path) -ne [IO.Path]::GetFullPath($proxyPath)) { throw "Port $port belongs to an unknown process. Refusing to send credentials to it." }
} else {
  $proxy = Start-Process -FilePath $proxyPath -ArgumentList @('-config',$configPath) -WindowStyle Hidden -PassThru
  for ($attempt = 0; $attempt -lt 60; $attempt++) {
    Start-Sleep -Milliseconds 250
    $listener = Get-NetTCPConnection -LocalAddress 127.0.0.1 -LocalPort $port -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($listener -and $listener.OwningProcess -eq $proxy.Id) { break }
    if ($proxy.HasExited) { throw "CLIProxyAPI exited with code $($proxy.ExitCode)." }
  }
}
if (-not $listener) { throw "CLIProxyAPI did not start on 127.0.0.1:$port." }

$baseUrl = "http://127.0.0.1:$port"
$headers = @{ Authorization = "Bearer $proxyKey" }
$availableModels = @((Invoke-RestMethod -Uri "$baseUrl/v1/models" -Headers $headers -Method Get -TimeoutSec 30).data.id)
if ($ProxyModel -notin $availableModels) { throw "Model '$ProxyModel' is not currently exposed by the local proxy." }

$provider = [string]$modelCapability.Value.provider
$smallProfile = if ($provider -eq 'claude' -and $capabilities.models.PSObject.Properties['claude--haiku']) { 'claude--haiku' } elseif ($capabilities.models.PSObject.Properties['codex--luna']) { 'codex--luna' } else { $Model }
$smallModel = [string]$capabilities.models.PSObject.Properties[$smallProfile].Value.exact_model_id
$env:ANTHROPIC_BASE_URL = $baseUrl
$env:ANTHROPIC_AUTH_TOKEN = $proxyKey
$env:NO_PROXY = '127.0.0.1,localhost'
$env:ANTHROPIC_MODEL = $ProxyModel
$env:ANTHROPIC_SMALL_FAST_MODEL = $smallModel
$env:ANTHROPIC_DEFAULT_OPUS_MODEL = $ProxyModel
$env:ANTHROPIC_DEFAULT_SONNET_MODEL = $ProxyModel
$env:ANTHROPIC_DEFAULT_HAIKU_MODEL = $smallModel
$env:CLAUDE_CODE_ALWAYS_ENABLE_EFFORT = '1'
$env:CLAUDE_CODE_MAX_TOOL_USE_CONCURRENCY = '3'
$env:CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS = '1'
$env:CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC = '1'
$env:CLAUDE_CODE_SKIP_FAST_MODE_NETWORK_ERRORS = '1'
$env:ENABLE_TOOL_SEARCH = 'false'

$heavyLock = Join-Path $installRoot 'state\sol-heavy.lock'
$ownsHeavyLock = $false
if ($Model -eq 'codex--sol' -and $Effort -in @('xhigh','max')) {
  New-Item -ItemType Directory -Force -Path (Split-Path $heavyLock) | Out-Null
  if (Test-Path $heavyLock) {
    $record = Get-Content -Raw -LiteralPath $heavyLock -ErrorAction SilentlyContinue
    $parts = $record -split '\|'
    $ownerPid = if ($parts.Count -gt 1) { [int]$parts[1] } else { 0 }
    if ($ownerPid -and (Get-Process -Id $ownerPid -ErrorAction SilentlyContinue)) { throw 'A Sol xhigh/max chat or worker is already active.' }
    Remove-Item -LiteralPath $heavyLock -Force
  }
  $stream = [IO.File]::Open($heavyLock,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
  try {
    $bytes = [Text.Encoding]::UTF8.GetBytes("main|$PID|$Model|$Effort|$([DateTime]::UtcNow.ToString('o'))")
    $stream.Write($bytes,0,$bytes.Length)
  } finally { $stream.Dispose() }
  $ownsHeavyLock = $true
}

try {
  & $claudePath --model $ProxyModel --effort $Effort @ClaudeArgs
  exit $LASTEXITCODE
} finally {
  if ($ownsHeavyLock -and (Test-Path $heavyLock)) {
    $record = Get-Content -Raw -LiteralPath $heavyLock -ErrorAction SilentlyContinue
    if ($record -match "^main\|$PID\|") { Remove-Item -LiteralPath $heavyLock -Force }
  }
}
