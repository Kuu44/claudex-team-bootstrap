[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path $PSScriptRoot -Parent
$failures = [Collections.Generic.List[string]]::new()

foreach ($file in Get-ChildItem $repoRoot -Recurse -Include *.ps1,*.psm1 -File) {
  $tokens = $null
  $errors = $null
  [Management.Automation.Language.Parser]::ParseFile($file.FullName,[ref]$tokens,[ref]$errors) | Out-Null
  foreach ($error in @($errors)) { $failures.Add("PowerShell parse: $($file.FullName): $($error.Message)") }
}

foreach ($file in Get-ChildItem $repoRoot -Recurse -Filter *.json -File) {
  try { Get-Content -Raw $file.FullName | ConvertFrom-Json | Out-Null }
  catch { $failures.Add("JSON parse: $($file.FullName): $($_.Exception.Message)") }
}

$scannedFiles = Get-ChildItem $repoRoot -Recurse -File | Where-Object { $_.Extension -in '.ps1','.psm1','.cmd','.md','.json','.yaml' -and $_.FullName -ne $PSCommandPath }
$allText = ($scannedFiles | ForEach-Object { Get-Content -Raw $_.FullName }) -join "`n"
foreach ($forbidden in @('codex--gpt-5.6','claude--claude-','.claude\state\worker-slots','router-sol-','router-terra-','router-luna-')) {
  if ($allText.Contains($forbidden)) { $failures.Add("Legacy machine-specific token remains: $forbidden") }
}
if ($allText -match '(?i)(sk-ant-[A-Za-z0-9_-]{16,}|ghp_[A-Za-z0-9]{20,}|clx-[a-f0-9]{32,})') { $failures.Add('A credential-shaped literal appears in the repository.') }

$module = Get-Content -Raw (Join-Path $repoRoot 'scripts\ClaudexBootstrap.psm1')
if ($module -notmatch 'host: "127\.0\.0\.1"') { $failures.Add('Proxy config is not pinned to loopback.') }
if ($module -notmatch "beforeSessionStart" -or $module -notmatch "SessionStart hooks changed") { $failures.Add('SessionStart preservation guard is missing.') }
if ($allText -notmatch 'ullAvailPhys') { $failures.Add('RAM policy does not use available physical memory.') }

if ($failures.Count) {
  $failures | ForEach-Object { Write-Error $_ -ErrorAction Continue }
  throw "$($failures.Count) static check(s) failed."
}
Write-Host 'Static validation passed.' -ForegroundColor Green
