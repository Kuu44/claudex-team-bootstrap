Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

function Write-Step {
  param([string]$Message)
  Write-Host "`n==> $Message" -ForegroundColor Cyan
}

function ConvertTo-YamlQuoted {
  param([string]$Value)
  return '"' + (($Value -replace '\\','\\') -replace '"','\"') + '"'
}

function New-RandomHex {
  param([int]$Bytes = 32)
  $buffer = New-Object byte[] $Bytes
  $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
  try { $rng.GetBytes($buffer) } finally { $rng.Dispose() }
  return -join ($buffer | ForEach-Object { $_.ToString('x2') })
}

function Get-ClaudexPaths {
  $claudeRoot = Join-Path $env:USERPROFILE '.claude'
  $root = Join-Path $claudeRoot 'claudex'
  [pscustomobject]@{
    Root = $root
    Bin = Join-Path $root 'bin'
    Hooks = Join-Path $root 'hooks'
    Proxy = Join-Path $root 'proxy'
    Auth = Join-Path $root 'proxy\auth'
    Config = Join-Path $root 'proxy\config.yaml'
    State = Join-Path $root 'state.json'
    Capabilities = Join-Path $root 'verified-capabilities.json'
    Verification = Join-Path $root 'verification-report.json'
    Manifest = Join-Path $root 'install-state.json'
    Backups = Join-Path $root 'backups'
    ClaudeRoot = $claudeRoot
    Agents = Join-Path $claudeRoot 'agents'
    Settings = Join-Path $claudeRoot 'settings.json'
    ClaudeMd = Join-Path $claudeRoot 'CLAUDE.md'
  }
}

function Protect-PrivateDirectory {
  param([string]$Path)
  New-Item -ItemType Directory -Force -Path $Path | Out-Null
  if ($env:OS -ne 'Windows_NT') { return }
  $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
  & icacls.exe $Path '/inheritance:r' '/grant:r' "*$sid`:(OI)(CI)F" '*S-1-5-18:(OI)(CI)F' '*S-1-5-32-544:(OI)(CI)F' '/T' '/C' | Out-Null
  if ($LASTEXITCODE -ne 0) { throw "Failed to restrict ACLs on $Path." }
}

function Resolve-ClaudeCode {
  $candidates = @()
  $command = Get-Command claude -ErrorAction SilentlyContinue
  if ($command) { $candidates += $command.Source }
  $candidates += (Join-Path $env:USERPROFILE '.local\bin\claude.exe')
  $bundleRoot = Join-Path $env:APPDATA 'Claude\claude-code'
  if (Test-Path $bundleRoot) {
    $candidates += @(Get-ChildItem $bundleRoot -Filter 'claude.exe' -File -Recurse -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName)
  }
  $installed = foreach ($candidate in @($candidates | Where-Object { $_ -and (Test-Path $_) } | Select-Object -Unique)) {
    $versionText = & $candidate --version 2>$null
    if ($versionText -match '(\d+\.\d+\.\d+)') {
      [pscustomobject]@{ Path=$candidate; Version=[version]$Matches[1] }
    }
  }
  return [string]($installed | Sort-Object Version -Descending | Select-Object -First 1).Path
}

function Install-ClaudeCode {
  param([switch]$SkipInstall,[switch]$DryRun)
  $existing = Resolve-ClaudeCode
  if ($existing) { return [string]$existing }
  if ($SkipInstall) { throw 'Claude Code is not installed and -SkipToolInstall was specified.' }
  if ($DryRun) { return '<official-claude-installer>' }
  Write-Step 'Installing Claude Code from Anthropic'
  $installer = Join-Path $env:TEMP "claude-install-$([guid]::NewGuid().ToString('N')).ps1"
  try {
    Invoke-WebRequest -UseBasicParsing -Uri 'https://claude.ai/install.ps1' -OutFile $installer
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $installer
    if ($LASTEXITCODE -ne 0) { throw "Claude Code installer exited $LASTEXITCODE." }
  } finally {
    Remove-Item -LiteralPath $installer -Force -ErrorAction SilentlyContinue
  }
  $installed = Resolve-ClaudeCode
  if (-not $installed) { throw 'Claude Code installation finished but claude.exe was not found.' }
  & $installed --version
  return [string]$installed
}

function Install-CLIProxyAPI {
  param(
    [string]$Version,[string]$InstallRoot,[string]$Asset,
    [string]$ExpectedArchiveSha256,[string]$ExpectedExeSha256,
    [switch]$SkipInstall,[switch]$DryRun
  )
  $versionRoot = Join-Path $InstallRoot $Version
  $existing = Join-Path $versionRoot 'cli-proxy-api.exe'
  if (Test-Path $existing) {
    $existingHash = (Get-FileHash -LiteralPath $existing -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($existingHash -ne $ExpectedExeSha256) { throw "Existing CLIProxyAPI binary hash mismatch at $existing." }
    return $existing
  }
  if ($SkipInstall) { throw "CLIProxyAPI $Version is not installed and -SkipToolInstall was specified." }
  if ($DryRun) { return "<CLIProxyAPI-$Version-$Asset>" }
  Write-Step "Downloading and verifying CLIProxyAPI $Version"
  New-Item -ItemType Directory -Force -Path $versionRoot | Out-Null
  $base = "https://github.com/router-for-me/CLIProxyAPI/releases/download/v$Version"
  $archive = Join-Path $env:TEMP $Asset
  $checksums = Join-Path $env:TEMP "CLIProxyAPI-$Version-checksums.txt"
  try {
    Invoke-WebRequest -UseBasicParsing -Uri "$base/$Asset" -OutFile $archive
    $archiveHash = (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($archiveHash -ne $ExpectedArchiveSha256) { throw "Pinned CLIProxyAPI archive hash mismatch. Expected $ExpectedArchiveSha256; got $archiveHash." }
    Invoke-WebRequest -UseBasicParsing -Uri "$base/checksums.txt" -OutFile $checksums
    $line = Get-Content $checksums | Where-Object { $_ -match "(?i)$([regex]::Escape($Asset))$" } | Select-Object -First 1
    if (-not $line -or $line -notmatch '^([a-fA-F0-9]{64})\s+\*?') { throw "No upstream SHA-256 entry found for $Asset." }
    if ($Matches[1].ToLowerInvariant() -ne $ExpectedArchiveSha256) { throw 'Upstream checksum no longer matches the reviewed pinned checksum.' }
    Expand-Archive -LiteralPath $archive -DestinationPath $versionRoot -Force
  } finally {
    Remove-Item -LiteralPath $archive,$checksums -Force -ErrorAction SilentlyContinue
  }
  $exe = Get-ChildItem $versionRoot -Filter 'cli-proxy-api.exe' -File -Recurse | Select-Object -First 1
  if (-not $exe) { throw 'CLIProxyAPI archive did not contain cli-proxy-api.exe.' }
  if ($exe.FullName -ne $existing) { Copy-Item -LiteralPath $exe.FullName -Destination $existing -Force }
  $exeHash = (Get-FileHash -LiteralPath $existing -Algorithm SHA256).Hash.ToLowerInvariant()
  if ($exeHash -ne $ExpectedExeSha256) { throw "Extracted CLIProxyAPI executable hash mismatch. Expected $ExpectedExeSha256; got $exeHash." }
  return $existing
}
function Read-AnthropicApiKey {
  $secure = Read-Host 'Paste your Anthropic Console API key (input is hidden)' -AsSecureString
  $ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
  try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr) }
  finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr) }
}

function Write-ProxyConfig {
  param(
    [pscustomobject]$Context,
    [hashtable]$Targets,
    [string]$AnthropicApiKey
  )
  $lines = @(
    'host: "127.0.0.1"',
    "port: $($Context.Port)",
    "auth-dir: $(ConvertTo-YamlQuoted $Context.AuthDir)",
    'api-keys:',
    "  - $(ConvertTo-YamlQuoted $Context.ProxyKey)",
    'debug: false',
    'logging-to-file: false',
    'request-log: false',
    'usage-statistics-enabled: false',
    'remote-management:',
    '  allow-remote: false',
    '  secret-key: ""',
    '  disable-control-panel: true',
    'request-retry: 2',
    'routing:',
    '  strategy: "round-robin"',
    '  session-affinity: true',
    '  session-affinity-ttl: "1h"'
  )
  if ($AnthropicApiKey) {
    $lines += 'claude-api-key:'
    $lines += "  - api-key: $(ConvertTo-YamlQuoted $AnthropicApiKey)"
    if ($Targets) {
      $lines += '    models:'
      foreach ($key in @('haiku','sonnet','opus','fable')) {
        if (-not $Targets.ContainsKey($key)) { continue }
        $lines += "      - name: $(ConvertTo-YamlQuoted $Targets[$key])"
        $lines += "        alias: $(ConvertTo-YamlQuoted "claude--$key")"
        $lines += '        force-mapping: false'
      }
    }
  }
  if ($Targets) {
    $lines += 'oauth-model-alias:'
    $lines += '  codex:'
    foreach ($key in @('luna','terra','sol')) {
      if (-not $Targets.ContainsKey($key)) { continue }
      $lines += "    - name: $(ConvertTo-YamlQuoted $Targets[$key])"
      $lines += "      alias: $(ConvertTo-YamlQuoted "codex--$key")"
      $lines += '      fork: false'
    }
    if (-not $AnthropicApiKey) {
      $lines += '  claude:'
      foreach ($key in @('haiku','sonnet','opus','fable')) {
        if (-not $Targets.ContainsKey($key)) { continue }
        $lines += "    - name: $(ConvertTo-YamlQuoted $Targets[$key])"
        $lines += "      alias: $(ConvertTo-YamlQuoted "claude--$key")"
        $lines += '      fork: false'
      }
    }
  }
  $temp = "$($Context.ConfigPath).tmp-$([guid]::NewGuid().ToString('N'))"
  $lines -join "`r`n" | Set-Content -LiteralPath $temp -Encoding UTF8
  Move-Item -LiteralPath $temp -Destination $Context.ConfigPath -Force
}

function Get-PortOwner {
  param([int]$Port)
  $connection = Get-NetTCPConnection -LocalAddress 127.0.0.1 -LocalPort $Port -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
  if (-not $connection) { return $null }
  $process = Get-Process -Id $connection.OwningProcess -ErrorAction SilentlyContinue
  [pscustomobject]@{ Pid=$connection.OwningProcess; Path=if($process){$process.Path}else{''} }
}

function Stop-OwnedProxy {
  param([int]$Port,[string]$ProxyPath)
  $owner = Get-PortOwner $Port
  if (-not $owner) { return }
  if ($owner.Path -and ([IO.Path]::GetFullPath($owner.Path) -eq [IO.Path]::GetFullPath($ProxyPath))) {
    Stop-Process -Id $owner.Pid -Force
    Start-Sleep -Milliseconds 400
    return
  }
  throw "Port $Port is already owned by PID $($owner.Pid) ($($owner.Path)). Refusing to send credentials to an unknown listener."
}

function Start-OwnedProxy {
  param([pscustomobject]$Context)
  Stop-OwnedProxy -Port $Context.Port -ProxyPath $Context.ProxyPath
  $process = Start-Process -FilePath $Context.ProxyPath -ArgumentList @('-config',$Context.ConfigPath) -WindowStyle Hidden -PassThru
  for ($i=0; $i -lt 80; $i++) {
    Start-Sleep -Milliseconds 250
    $owner = Get-PortOwner $Context.Port
    if ($owner -and $owner.Pid -eq $process.Id) { return $process }
    if ($process.HasExited) { throw "CLIProxyAPI exited with code $($process.ExitCode)." }
  }
  throw "CLIProxyAPI did not listen on 127.0.0.1:$($Context.Port)."
}

function Invoke-ProxyRequest {
  param([pscustomobject]$Context,[string]$Path,[string]$Method='Get',[object]$Body=$null)
  $headers = @{ Authorization="Bearer $($Context.ProxyKey)"; 'x-api-key'=$Context.ProxyKey; 'anthropic-version'='2023-06-01' }
  $uri = "http://127.0.0.1:$($Context.Port)$Path"
  if ($Body -ne $null) {
    return Invoke-RestMethod -Uri $uri -Method $Method -Headers $headers -ContentType 'application/json' -Body ($Body | ConvertTo-Json -Depth 20 -Compress) -TimeoutSec 180
  }
  return Invoke-RestMethod -Uri $uri -Method $Method -Headers $headers -TimeoutSec 30
}

function Select-ClaudeTarget {
  param([string[]]$Ids,[string]$Family)
  $patterns = switch ($Family) {
    'haiku' { @('^claude-haiku-','haiku') }
    'sonnet' { @('^claude-sonnet-5$','^claude-sonnet-','sonnet') }
    'opus' { @('^claude-opus-4-8$','^claude-opus-','opus') }
    'fable' { @('^claude-fable-','fable') }
  }
  foreach ($pattern in $patterns) {
    $match = @($Ids | Where-Object { $_ -match $pattern } | Sort-Object -Descending | Select-Object -First 1)
    if ($match) { return [string]$match[0] }
  }
  return $null
}

function Get-ModelTargets {
  param([object[]]$Models,[pscustomobject]$BootstrapConfig)
  $allIds = @($Models | ForEach-Object { [string]$_.id } | Where-Object { $_ })
  $openai = @($allIds | Where-Object { $_ -match '^gpt-' })
  $anthropic = @($allIds | Where-Object { $_ -match '^claude-' })
  $targets = @{}
  foreach ($key in @('luna','terra','sol')) {
    $exact = [string]$BootstrapConfig.codexModels.$key
    if ($exact -in $openai) { $targets[$key] = $exact; continue }
    if ($key -eq 'terra') { throw "Required default Codex model '$exact' is not exposed by this account." }
    Write-Warning "Optional Codex model '$exact' is not exposed; its launcher and workers will remain unavailable."
  }
  foreach ($family in @('haiku','sonnet','opus','fable')) {
    $selected = Select-ClaudeTarget -Ids $anthropic -Family $family
    if ($selected) { $targets[$family] = $selected }
  }
  if (-not ($targets.ContainsKey('haiku') -or $targets.ContainsKey('sonnet') -or $targets.ContainsKey('opus') -or $targets.ContainsKey('fable'))) { throw 'No Claude-family model was exposed by this account.' }
  return $targets
}

function Test-Capabilities {
  param([pscustomobject]$Context,[hashtable]$Targets)
  $requests = @()
  foreach ($family in @('luna','terra','sol')) {
    if (-not $Targets.ContainsKey($family)) { continue }
    foreach ($effort in @('low','medium','high','xhigh','max')) {
      $requests += [pscustomobject]@{ Provider='codex'; Family=$family; Alias="codex--$family"; Exact=$Targets[$family]; Effort=$effort }
    }
  }
  $claudeEffort = @{ haiku='low'; sonnet='medium'; opus='high'; fable='medium' }
  foreach ($family in @('haiku','sonnet','opus','fable')) {
    if ($Targets.ContainsKey($family)) { $requests += [pscustomobject]@{ Provider='claude'; Family=$family; Alias="claude--$family"; Exact=$Targets[$family]; Effort=$claudeEffort[$family] } }
  }
  $report = @()
  foreach ($test in $requests) {
    Write-Host "Verifying $($test.Provider) $($test.Exact) effort=$($test.Effort)..."
    $body = @{ model=$test.Alias; max_tokens=16; thinking=@{type='adaptive'}; output_config=@{effort=$test.Effort}; messages=@(@{role='user';content='Reply OK'}) }
    try {
      $response = Invoke-ProxyRequest -Context $Context -Path '/v1/messages' -Method Post -Body $body
      $responseModel = [string]$response.model
      $verified = $responseModel -in @($test.Alias,$test.Exact)
      $errorText = if ($verified) { '' } else { "Proxy returned unexpected model '$responseModel'." }
      $report += [pscustomobject]@{
        timestamp_utc=[DateTime]::UtcNow.ToString('o'); provider=$test.Provider; provider_evidence='provider-qualified alias and model registry'
        alias=$test.Alias; exact_model_id=$test.Exact; effort=$test.Effort; effort_evidence='HTTP acceptance by pinned CLIProxyAPI translator'
        status=200; response_model=$responseModel; verified=$verified; error=$errorText
      }
    } catch {
      $status = 0
      if ($_.Exception.Response -and $_.Exception.Response.StatusCode) { $status = [int]$_.Exception.Response.StatusCode }
      $report += [pscustomobject]@{ timestamp_utc=[DateTime]::UtcNow.ToString('o'); provider=$test.Provider; alias=$test.Alias; exact_model_id=$test.Exact; effort=$test.Effort; status=$status; response_model=''; verified=$false; error=$_.Exception.Message }
    }
  }
  if (-not ($report | Where-Object { $_.alias -eq 'codex--terra' -and $_.effort -eq 'medium' -and $_.verified })) {
    throw 'Terra-medium failed its real request; refusing to install a broken default.'
  }
  return $report
}

function New-CapabilityManifest {
  param([hashtable]$Targets,[object[]]$Report)
  $models = [ordered]@{}
  $aliases = [ordered]@{}
  foreach ($group in @($Report | Where-Object verified | Group-Object alias)) {
    $first = $group.Group | Select-Object -First 1
    $efforts = @($group.Group | ForEach-Object effort | Select-Object -Unique)
    $models[$group.Name] = [ordered]@{ provider=$first.provider; exact_model_id=$first.exact_model_id; efforts=$efforts; real_request_verified=$true }
    $aliases[$first.exact_model_id] = $group.Name
  }
  [ordered]@{ generated_utc=[DateTime]::UtcNow.ToString('o'); model_aliases=$aliases; models=$models }
}

function Add-ManagedClaudeBlock {
  param([pscustomobject]$Paths,[string]$TemplatePath,[string]$BackupRoot)
  $begin = '<!-- CLAUDEX-TEAM-BOOTSTRAP:BEGIN -->'
  $end = '<!-- CLAUDEX-TEAM-BOOTSTRAP:END -->'
  $managed = Get-Content -Raw $TemplatePath
  $block = "$begin`r`n$managed`r`n$end"
  $existing = if (Test-Path $Paths.ClaudeMd) { Get-Content -Raw $Paths.ClaudeMd } else { '' }
  if (Test-Path $Paths.ClaudeMd) { Copy-Item $Paths.ClaudeMd (Join-Path $BackupRoot 'CLAUDE.md') -Force }
  $pattern = '(?s)\s*' + [regex]::Escape($begin) + '.*?' + [regex]::Escape($end)
  $without = [regex]::Replace($existing,$pattern,'').TrimEnd()
  $result = if ($without) { "$without`r`n`r`n$block`r`n" } else { "$block`r`n" }
  $result | Set-Content -LiteralPath $Paths.ClaudeMd -Encoding UTF8
}

function Add-SettingHook {
  param([object]$Settings,[string]$Event,[string]$Matcher,[string]$Command,[int]$Timeout)
  if (-not $Settings.hooks.PSObject.Properties[$Event]) { $Settings.hooks | Add-Member -NotePropertyName $Event -NotePropertyValue @() }
  $entries = @($Settings.hooks.$Event)
  $exists = $entries | Where-Object { @($_.hooks).command -contains $Command }
  if ($exists) { return }
  $entry = [ordered]@{}
  if ($Matcher) { $entry.matcher = $Matcher }
  $entry.hooks = @([pscustomobject]@{ type='command'; command=$Command; timeout=$Timeout })
  $Settings.hooks.$Event = $entries + [pscustomobject]$entry
}

function Merge-ClaudeSettings {
  param([pscustomobject]$Paths,[string]$BackupRoot)
  $settings = if (Test-Path $Paths.Settings) { Get-Content -Raw $Paths.Settings | ConvertFrom-Json } else { [pscustomobject]@{} }
  $beforeSessionStart = if ($settings.PSObject.Properties['hooks'] -and $settings.hooks.PSObject.Properties['SessionStart']) { $settings.hooks.SessionStart | ConvertTo-Json -Depth 100 -Compress } else { '__missing__' }
  if (-not $settings.PSObject.Properties['env']) { $settings | Add-Member -NotePropertyName env -NotePropertyValue ([pscustomobject]@{}) }
  $installedEnv = [ordered]@{ CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS='1'; CLAUDE_CODE_MAX_TOOL_USE_CONCURRENCY='3'; ENABLE_TOOL_SEARCH='false' }
  $previousEnv = [ordered]@{}
  foreach ($key in $installedEnv.Keys) {
    $property = $settings.env.PSObject.Properties[$key]
    $previousEnv[$key] = [pscustomobject]@{ exists=[bool]$property; value=if($property){$property.Value}else{$null} }
    $settings.env | Add-Member -NotePropertyName $key -NotePropertyValue $installedEnv[$key] -Force
  }
  if (-not $settings.PSObject.Properties['hooks']) { $settings | Add-Member -NotePropertyName hooks -NotePropertyValue ([pscustomobject]@{}) }
  $prefix = 'powershell.exe -NoProfile -ExecutionPolicy Bypass -File'
  $hookPath = ($Paths.Hooks -replace '\\','/')
  $commands = @(
    [pscustomobject]@{Event='PreToolUse';Matcher='Agent|Task';Name='ram-agent-guard.ps1';Timeout=10},
    [pscustomobject]@{Event='PreToolUse';Matcher='Agent|Task';Name='pin-agent-model.ps1';Timeout=5},
    [pscustomobject]@{Event='SubagentStart';Matcher='';Name='agent-slot-start.ps1';Timeout=5},
    [pscustomobject]@{Event='SubagentStop';Matcher='';Name='agent-slot-stop.ps1';Timeout=5},
    [pscustomobject]@{Event='SubagentStop';Matcher='';Name='release-sol-heavy-lock.ps1';Timeout=5},
    [pscustomobject]@{Event='SessionEnd';Matcher='';Name='agent-slot-session-end.ps1';Timeout=5}
  )
  $owned = @()
  foreach ($item in $commands) {
    $command = "$prefix `"$hookPath/$($item.Name)`""
    Add-SettingHook -Settings $settings -Event $item.Event -Matcher $item.Matcher -Command $command -Timeout $item.Timeout
    $owned += $command
  }
  $afterSessionStart = if ($settings.hooks.PSObject.Properties['SessionStart']) { $settings.hooks.SessionStart | ConvertTo-Json -Depth 100 -Compress } else { '__missing__' }
  if ($beforeSessionStart -ne $afterSessionStart) { throw 'SessionStart hooks changed during settings merge.' }
  if (Test-Path $Paths.Settings) { Copy-Item $Paths.Settings (Join-Path $BackupRoot 'settings.json') -Force }
  $temp = "$($Paths.Settings).tmp-$([guid]::NewGuid().ToString('N'))"
  $settings | ConvertTo-Json -Depth 100 | Set-Content -LiteralPath $temp -Encoding UTF8
  Move-Item -LiteralPath $temp -Destination $Paths.Settings -Force
  return [pscustomobject]@{ Commands=$owned; PreviousEnv=[pscustomobject]$previousEnv; InstalledEnv=[pscustomobject]$installedEnv }
}

function Deploy-Claudex {
  param([string]$RepoRoot,[pscustomobject]$Context,[object]$Capabilities,[string]$ClaudePath)
  $paths = Get-ClaudexPaths
  $Capabilities = $Capabilities | ConvertTo-Json -Depth 100 | ConvertFrom-Json
  $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
  $backupRoot = Join-Path $paths.Backups $stamp
  New-Item -ItemType Directory -Force -Path $paths.Bin,$paths.Hooks,$paths.Agents,$backupRoot | Out-Null
  Copy-Item (Join-Path $RepoRoot 'assets\launchers\*') $paths.Bin -Force
  Copy-Item (Join-Path $RepoRoot 'assets\hooks\*') $paths.Hooks -Force
  $Capabilities | ConvertTo-Json -Depth 100 | Set-Content -LiteralPath $paths.Capabilities -Encoding UTF8
  $Context.VerificationReport | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $paths.Verification -Encoding UTF8
  [ordered]@{ proxyPath=$Context.ProxyPath; configPath=$Context.ConfigPath; port=$Context.Port; claudePath=$ClaudePath; installedUtc=[DateTime]::UtcNow.ToString('o') } | ConvertTo-Json | Set-Content -LiteralPath $paths.State -Encoding UTF8

  $oldManifest = if (Test-Path $paths.Manifest) { Get-Content -Raw $paths.Manifest | ConvertFrom-Json } else { $null }
  if ($oldManifest) {
    foreach ($file in @($oldManifest.agentFiles)) {
      if ($file -and (Test-Path $file)) { Remove-Item -LiteralPath $file -Force }
    }
  }
  $descriptions = @{ luna='lightweight Codex worker'; terra='general Codex worker'; sol='hard-task Codex worker'; haiku='lightweight Claude worker'; sonnet='general Claude worker'; opus='hard-task Claude worker'; fable='planning Claude worker' }
  $agentFiles = @()
  foreach ($property in $Capabilities.models.PSObject.Properties) {
    $alias = $property.Name
    $family = ($alias -split '--',2)[1]
    foreach ($effort in @($property.Value.efforts)) {
      $name = "claudex-$family-$effort"
      $body = @"
---
name: $name
description: $($descriptions[$family]); exact model $($property.Value.exact_model_id), verified effort $effort.
model: $alias
effort: $effort
maxTurns: 40
---

Complete the bounded task and return concise evidence. Do not recursively delegate. The lead owns synthesis and final verification.
"@
      $file = Join-Path $paths.Agents "$name.md"
      $body | Set-Content -LiteralPath $file -Encoding UTF8 -NoNewline
      $agentFiles += $file
    }
  }
  Add-ManagedClaudeBlock -Paths $paths -TemplatePath (Join-Path $RepoRoot 'assets\CLAUDE.managed.md') -BackupRoot $backupRoot
  $settingsMerge = Merge-ClaudeSettings -Paths $paths -BackupRoot $backupRoot
  if ($oldManifest -and $oldManifest.PSObject.Properties['previousEnv']) { $settingsMerge.PreviousEnv = $oldManifest.previousEnv }
  $hookCommands = @($settingsMerge.Commands)
  $oldUserPath = [Environment]::GetEnvironmentVariable('Path','User')
  $parts = @($oldUserPath -split ';' | Where-Object { $_ })
  if ($paths.Bin -notin $parts) { [Environment]::SetEnvironmentVariable('Path',(($parts + $paths.Bin) -join ';'),'User') }
  if ($paths.Bin -notin ($env:Path -split ';')) { $env:Path += ";$($paths.Bin)" }
  [ordered]@{ version=2; installedUtc=[DateTime]::UtcNow.ToString('o'); agentFiles=$agentFiles; hookCommands=$hookCommands; previousEnv=$settingsMerge.PreviousEnv; installedEnv=$settingsMerge.InstalledEnv; previousUserPath=$oldUserPath; backupRoot=$backupRoot; authDir=$paths.Auth; configPath=$paths.Config } | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $paths.Manifest -Encoding UTF8
  Protect-PrivateDirectory $paths.Root
}

function Confirm-ProviderRisk {
  param([string]$AuthMode,[switch]$Accepted)
  if ($Accepted) { return }
  Write-Warning 'CLIProxyAPI is a third-party credential broker. OpenAI documents ChatGPT OAuth for official Codex clients, not this proxy.'
  if ($AuthMode -eq 'SubscriptionOAuthExperimental') {
    Write-Warning 'Anthropic prohibits third parties from offering Claude.ai subscription login. This mode is unsupported for company deployment.'
  }
  $answer = Read-Host 'Type I UNDERSTAND to continue with per-user local credentials'
  if ($answer -ne 'I UNDERSTAND') { throw 'Provider-risk acknowledgement was not accepted.' }
}

function Install-ClaudexTeam {
  [CmdletBinding()]
  param(
    [string]$RepoRoot,
    [string]$AuthMode,
    [switch]$AcceptProviderTermsRisk,
    [switch]$SkipToolInstall,
    [switch]$SkipAuth,
    [switch]$SkipVerification,
    [switch]$Reauth,
    [switch]$DryRun,
    [int]$Port
  )
  if ($env:OS -ne 'Windows_NT') { throw 'This bootstrap currently supports Windows only.' }
  $bootstrap = Get-Content -Raw (Join-Path $RepoRoot 'config\bootstrap.json') | ConvertFrom-Json
  $paths = Get-ClaudexPaths
  if ($DryRun) {
    Write-Host "DRY RUN: would install Claude Code, CLIProxyAPI $($bootstrap.cliProxyVersion), request provider consent, run Codex auth, configure $AuthMode, test models, and deploy to $($paths.Root)."
    return
  }
  if ($SkipAuth -and (Test-Path $paths.State) -and (Test-Path $paths.Capabilities)) {
    $state = Get-Content -Raw $paths.State | ConvertFrom-Json
    $capabilities = Get-Content -Raw $paths.Capabilities | ConvertFrom-Json
    $verification = if (Test-Path $paths.Verification) { @(Get-Content -Raw $paths.Verification | ConvertFrom-Json) } else { @() }
    $context = [pscustomobject]@{ ProxyPath=$state.proxyPath; ConfigPath=$state.configPath; Port=[int]$state.port; VerificationReport=$verification }
    Deploy-Claudex -RepoRoot $RepoRoot -Context $context -Capabilities $capabilities -ClaudePath $state.claudePath
    Write-Host 'Updated managed files without re-running OAuth.' -ForegroundColor Green
    return
  }
  Confirm-ProviderRisk -AuthMode $AuthMode -Accepted:$AcceptProviderTermsRisk
  $claudePath = Install-ClaudeCode -SkipInstall:$SkipToolInstall
  New-Item -ItemType Directory -Force -Path $paths.Root,$paths.Proxy,$paths.Auth,$paths.Backups | Out-Null
  Protect-PrivateDirectory $paths.Root
  $proxyInstallRoot = Join-Path $env:LOCALAPPDATA 'ClaudexTeamBootstrap\CLIProxyAPI'
  $archKey = if ($env:PROCESSOR_ARCHITECTURE -match 'ARM64') { 'arm64' } else { 'amd64' }
  $assetConfig = $bootstrap.cliProxyAssets.$archKey
  $proxyPath = Install-CLIProxyAPI -Version $bootstrap.cliProxyVersion -InstallRoot $proxyInstallRoot -Asset $assetConfig.file -ExpectedArchiveSha256 $assetConfig.archiveSha256 -ExpectedExeSha256 $assetConfig.exeSha256 -SkipInstall:$SkipToolInstall
  $proxyKey = "clx-$(New-RandomHex 32)"
  $anthropicKey = $null
  if ($AuthMode -eq 'AnthropicApiKey') { $anthropicKey = Read-AnthropicApiKey }
  $context = [pscustomobject]@{ ProxyPath=$proxyPath; ConfigPath=$paths.Config; AuthDir=$paths.Auth; Port=$Port; ProxyKey=$proxyKey; VerificationReport=@() }
  Write-ProxyConfig -Context $context -Targets $null -AnthropicApiKey $anthropicKey
  if (-not $SkipAuth) {
    $codexFiles = @(Get-ChildItem $paths.Auth -Filter 'codex*.json' -File -ErrorAction SilentlyContinue)
    if ($Reauth -or -not $codexFiles) {
      Write-Step 'Complete Codex OAuth in the browser'
      & $proxyPath -config $paths.Config -codex-login
      if ($LASTEXITCODE -ne 0) { throw "Codex OAuth exited $LASTEXITCODE." }
    }
    if ($AuthMode -eq 'SubscriptionOAuthExperimental') {
      Write-Step 'Complete experimental Claude subscription OAuth in the browser'
      & $proxyPath -config $paths.Config -claude-login
      if ($LASTEXITCODE -ne 0) { throw "Claude OAuth exited $LASTEXITCODE." }
    }
  }
  $process = Start-OwnedProxy $context
  try {
    $catalog = (Invoke-ProxyRequest -Context $context -Path '/v1/models').data
    $targets = Get-ModelTargets -Models $catalog -BootstrapConfig $bootstrap
    Stop-OwnedProxy -Port $Port -ProxyPath $proxyPath
    Write-ProxyConfig -Context $context -Targets $targets -AnthropicApiKey $anthropicKey
    $process = Start-OwnedProxy $context
    if ($SkipVerification) { throw '-SkipVerification is allowed only on update after an existing verified install.' }
    $report = Test-Capabilities -Context $context -Targets $targets
    $context.VerificationReport = $report
    $capabilities = New-CapabilityManifest -Targets $targets -Report $report
    Deploy-Claudex -RepoRoot $RepoRoot -Context $context -Capabilities $capabilities -ClaudePath $claudePath
  } catch {
    Stop-OwnedProxy -Port $Port -ProxyPath $proxyPath
    throw
  }
  Write-Host "`nInstalled. Open a new terminal and run: claudex" -ForegroundColor Green
  Write-Host 'Normal `claude` remains separate and keeps its native Anthropic authentication.'
}

function Invoke-ClaudexDoctor {
  [CmdletBinding()]
  param([switch]$RepairSlots)
  $paths = Get-ClaudexPaths
  if (-not (Test-Path $paths.State)) { throw 'Claudex is not installed for this user.' }
  $state = Get-Content -Raw $paths.State | ConvertFrom-Json
  if ($RepairSlots) {
    $slotDir = Join-Path $paths.Root 'state\worker-slots'
    foreach ($slot in @(Get-ChildItem $slotDir -Filter '*.json' -File -ErrorAction SilentlyContinue)) {
      Remove-Item -LiteralPath $slot.FullName -Force
    }
    Remove-Item -LiteralPath (Join-Path $paths.Root 'state\sol-heavy.lock') -Force -ErrorAction SilentlyContinue
  }
  $owner = Get-PortOwner ([int]$state.port)
  $proxyOwned = $false
  if ($owner -and $owner.Path) {
    $proxyOwned = [IO.Path]::GetFullPath($owner.Path) -eq [IO.Path]::GetFullPath([string]$state.proxyPath)
  }
  $result = [ordered]@{
    installed=$true
    proxyBinary=Test-Path $state.proxyPath
    config=Test-Path $state.configPath
    capabilities=Test-Path $paths.Capabilities
    claudeCode=Test-Path $state.claudePath
    proxyListening=[bool]$owner
    proxyOwned=$proxyOwned
    proxyHealthy=$proxyOwned
    proxyPid=if($owner){$owner.Pid}else{$null}
    codexCredentialCount=@(Get-ChildItem $paths.Auth -Filter 'codex*.json' -File -ErrorAction SilentlyContinue).Count
    claudeCredentialCount=@(Get-ChildItem $paths.Auth -Filter 'claude*.json' -File -ErrorAction SilentlyContinue).Count
  }
  [pscustomobject]$result | ConvertTo-Json
}

function Uninstall-ClaudexTeam {
  [CmdletBinding(SupportsShouldProcess)]
  param([switch]$RemoveCredentials)
  $paths = Get-ClaudexPaths
  if (-not (Test-Path $paths.Manifest)) { throw 'Install manifest not found; refusing an unscoped uninstall.' }
  $manifest = Get-Content -Raw $paths.Manifest | ConvertFrom-Json
  if (Test-Path $paths.State) {
    $state = Get-Content -Raw $paths.State | ConvertFrom-Json
    if ($PSCmdlet.ShouldProcess("127.0.0.1:$($state.port)",'Stop owned CLIProxyAPI process')) {
      Stop-OwnedProxy -Port ([int]$state.port) -ProxyPath $state.proxyPath
    }
  }
  if ($PSCmdlet.ShouldProcess($paths.Settings,'Remove owned hook entries')) {
    if (Test-Path $paths.Settings) {
      $settings = Get-Content -Raw $paths.Settings | ConvertFrom-Json
      foreach ($event in @('PreToolUse','SubagentStart','SubagentStop','SessionEnd')) {
        if (-not $settings.hooks.PSObject.Properties[$event]) { continue }
        $settings.hooks.$event = @($settings.hooks.$event | Where-Object {
          $commands = @($_.hooks | ForEach-Object command)
          -not ($commands | Where-Object { $_ -in @($manifest.hookCommands) })
        })
      }
      if ($manifest.PSObject.Properties['installedEnv'] -and $settings.PSObject.Properties['env']) {
        foreach ($property in $manifest.installedEnv.PSObject.Properties) {
          $current = $settings.env.PSObject.Properties[$property.Name]
          if (-not $current -or [string]$current.Value -ne [string]$property.Value) { continue }
          $previous = $manifest.previousEnv.PSObject.Properties[$property.Name].Value
          if ($previous.exists) {
            $settings.env | Add-Member -NotePropertyName $property.Name -NotePropertyValue $previous.value -Force
          } else {
            $settings.env.PSObject.Properties.Remove($property.Name)
          }
        }
      }
      $settings | ConvertTo-Json -Depth 100 | Set-Content $paths.Settings -Encoding UTF8
    }
    foreach ($file in @($manifest.agentFiles)) { if ($file -and (Test-Path $file)) { Remove-Item $file -Force } }
    if (Test-Path $paths.ClaudeMd) {
      $text = Get-Content -Raw $paths.ClaudeMd
      $pattern = '(?s)\s*<!-- CLAUDEX-TEAM-BOOTSTRAP:BEGIN -->.*?<!-- CLAUDEX-TEAM-BOOTSTRAP:END -->'
      [regex]::Replace($text,$pattern,'').Trim() | Set-Content $paths.ClaudeMd -Encoding UTF8
    }
    $currentPath = [Environment]::GetEnvironmentVariable('Path','User')
    $newPath = (@($currentPath -split ';' | Where-Object { $_ -and $_ -ne $paths.Bin }) -join ';')
    [Environment]::SetEnvironmentVariable('Path',$newPath,'User')
  }
  if ($RemoveCredentials -and $PSCmdlet.ShouldProcess($paths.Root,'Remove install root including OAuth credentials')) {
    Remove-Item $paths.Root -Recurse -Force
  } else {
    Write-Warning "OAuth credentials were preserved under $($paths.Auth). Use -RemoveCredentials to delete them explicitly."
  }
}

Export-ModuleMember -Function Install-ClaudexTeam,Invoke-ClaudexDoctor,Uninstall-ClaudexTeam
