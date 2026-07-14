[CmdletBinding(SupportsShouldProcess)]
param([switch]$RemoveCredentials)
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'scripts\ClaudexBootstrap.psm1') -Force
Uninstall-ClaudexTeam -RemoveCredentials:$RemoveCredentials -WhatIf:$WhatIfPreference
