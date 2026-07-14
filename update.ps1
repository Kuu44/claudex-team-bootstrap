[CmdletBinding()]
param([switch]$SkipVerification)
$ErrorActionPreference = 'Stop'
& (Join-Path $PSScriptRoot 'setup.ps1') -SkipAuth -SkipToolInstall -SkipVerification:$SkipVerification
exit $LASTEXITCODE
