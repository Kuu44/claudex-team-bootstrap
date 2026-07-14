$ErrorActionPreference = 'Stop'
$rawInput = [Console]::In.ReadToEnd()
$hookInput = if ($rawInput) { $rawInput | ConvertFrom-Json } else { $null }
$sessionId = if ($hookInput.session_id) { [string]$hookInput.session_id } else { 'unknown' }
$toolUseId = if ($hookInput.tool_use_id) { [string]$hookInput.tool_use_id } else { [guid]::NewGuid().ToString('N') }
$agentType = if ($hookInput.tool_input.subagent_type) { [string]$hookInput.tool_input.subagent_type } else { '' }
$requestedModel = if ($hookInput.tool_input.model) { [string]$hookInput.tool_input.model } else { '' }

Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class ClaudexRamStatus {
  [StructLayout(LayoutKind.Sequential)]
  public class MEMORYSTATUSEX {
    public uint dwLength = (uint)Marshal.SizeOf(typeof(MEMORYSTATUSEX));
    public uint dwMemoryLoad;
    public ulong ullTotalPhys;
    public ulong ullAvailPhys;
    public ulong ullTotalPageFile;
    public ulong ullAvailPageFile;
    public ulong ullTotalVirtual;
    public ulong ullAvailVirtual;
    public ulong ullAvailExtendedVirtual;
  }
  [DllImport("kernel32.dll", SetLastError = true)]
  public static extern bool GlobalMemoryStatusEx([In, Out] MEMORYSTATUSEX buffer);
}
'@
$memory = New-Object ClaudexRamStatus+MEMORYSTATUSEX
if (-not [ClaudexRamStatus]::GlobalMemoryStatusEx($memory)) { throw 'GlobalMemoryStatusEx failed.' }
$availableGB = [math]::Round(([double]$memory.ullAvailPhys) / 1GB,2)

$tier = if ($availableGB -ge 12) {
  [pscustomobject]@{ Cap=3; LunaOnly=$false }
} elseif ($availableGB -ge 8) {
  [pscustomobject]@{ Cap=2; LunaOnly=$false }
} elseif ($availableGB -ge 6) {
  [pscustomobject]@{ Cap=1; LunaOnly=$true }
} else {
  [pscustomobject]@{ Cap=0; LunaOnly=$true }
}

$pressureNames = @('chrome','msedge','firefox','brave','Docker Desktop','com.docker.backend','dockerd')
$pressureBytes = 0L
foreach ($process in @(Get-Process -ErrorAction SilentlyContinue)) {
  if ($pressureNames -contains $process.ProcessName) { $pressureBytes += [int64]$process.WorkingSet64 }
}
foreach ($process in @(Get-CimInstance Win32_Process -ErrorAction SilentlyContinue)) {
  $commandLine = [string]$process.CommandLine
  if ($commandLine -match '(?i)(npm|pnpm|yarn)\s+(run\s+)?dev|\b(vite|next\s+dev|webpack-dev-server|astro\s+dev|nuxt\s+dev|react-scripts\s+start)\b') {
    $live = Get-Process -Id $process.ProcessId -ErrorAction SilentlyContinue
    if ($live) { $pressureBytes += [int64]$live.WorkingSet64 }
  }
}
$pressureGB = [math]::Round($pressureBytes / 1GB,2)
$substantialPressure = $pressureGB -ge 2
$cap = $tier.Cap
$lunaOnly = $tier.LunaOnly
if ($substantialPressure) {
  if ($cap -ge 3) { $cap = 2 }
  elseif ($cap -eq 2) { $cap = 1; $lunaOnly = $true }
  elseif ($cap -eq 1) { $cap = 0 }
}

if ($cap -eq 0) {
  [Console]::Error.WriteLine("Agent spawn blocked: $availableGB GB physical RAM is available; pressure use is $pressureGB GB; the current cap is zero.")
  exit 2
}
$profilePath = Join-Path $env:USERPROFILE ".claude\agents\$agentType.md"
$isLunaWorker = $agentType -match '^claudex-luna-(low|medium|high|xhigh|max)$' -and (Test-Path $profilePath)
if ($lunaOnly -and -not $isLunaWorker) {
  [Console]::Error.WriteLine("Agent spawn blocked: $availableGB GB is available, so only one Luna/lightweight worker is permitted.")
  exit 2
}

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
  foreach ($slot in @(Get-ChildItem -LiteralPath $stateDir -Filter 'pending-*.json' -ErrorAction SilentlyContinue)) {
    if (((Get-Date)-$slot.LastWriteTime).TotalMinutes -gt 2) { Remove-Item -LiteralPath $slot.FullName -Force }
  }
  $activeCount = @(Get-ChildItem -LiteralPath $stateDir -Filter '*.json' -ErrorAction SilentlyContinue).Count
  if ($activeCount -ge $cap) {
    [Console]::Error.WriteLine("Agent spawn blocked: $activeCount worker slot(s) exist and the current cap is $cap with $availableGB GB available RAM.")
    exit 2
  }
  $slotPath = Join-Path $stateDir "pending-$(Get-IdHash "$sessionId|$toolUseId").json"
  [pscustomobject]@{
    session_id=$sessionId; tool_use_id=$toolUseId; agent_type=$agentType; requested_model=$requestedModel
    available_gb=$availableGB; pressure_gb=$pressureGB; cap=$cap; created_utc=[DateTime]::UtcNow.ToString('o')
  } | ConvertTo-Json -Compress | Set-Content -LiteralPath $slotPath -NoNewline
} finally {
  if ($hasMutex) { $mutex.ReleaseMutex() }
  $mutex.Dispose()
}

$toolText = if ($hookInput -and $hookInput.tool_input) { $hookInput.tool_input | ConvertTo-Json -Compress -Depth 10 } else { '' }
if ($toolText -match 'claudex-sol-(xhigh|max)') {
  $lockPath = Join-Path $env:USERPROFILE '.claude\claudex\state\sol-heavy.lock'
  New-Item -ItemType Directory -Force -Path (Split-Path $lockPath) | Out-Null
  if (Test-Path $lockPath) {
    $record = Get-Content -Raw -LiteralPath $lockPath -ErrorAction SilentlyContinue
    $parts = $record -split '\|'
    $staleMain = $parts[0] -eq 'main' -and $parts.Count -gt 1 -and -not (Get-Process -Id ([int]$parts[1]) -ErrorAction SilentlyContinue)
    if ($staleMain) { Remove-Item -LiteralPath $lockPath -Force }
  }
  if (Test-Path $lockPath) {
    Remove-Item -LiteralPath $slotPath -Force -ErrorAction SilentlyContinue
    [Console]::Error.WriteLine('Agent spawn blocked: one Sol xhigh/max chat or worker is already active.')
    exit 2
  }
  try {
    $stream = [IO.File]::Open($lockPath,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
    try {
      $bytes = [Text.Encoding]::UTF8.GetBytes("agent|$sessionId|$toolUseId|$([DateTime]::UtcNow.ToString('o'))")
      $stream.Write($bytes,0,$bytes.Length)
    } finally { $stream.Dispose() }
  } catch {
    Remove-Item -LiteralPath $slotPath -Force -ErrorAction SilentlyContinue
    [Console]::Error.WriteLine('Agent spawn blocked: another Sol xhigh/max worker won the lock.')
    exit 2
  }
}
exit 0
