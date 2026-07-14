[CmdletBinding()]
param([switch]$RepairSlots)
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'scripts\ClaudexBootstrap.psm1') -Force
Invoke-ClaudexDoctor -RepairSlots:$RepairSlots
