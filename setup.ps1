[CmdletBinding()]
param(
  [ValidateSet('AnthropicApiKey','SubscriptionOAuthExperimental')]
  [string]$AuthMode = 'AnthropicApiKey',
  [switch]$AcceptProviderTermsRisk,
  [switch]$SkipToolInstall,
  [switch]$SkipAuth,
  [switch]$SkipVerification,
  [switch]$Reauth,
  [switch]$DryRun,
  [int]$Port = 8317
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'scripts\ClaudexBootstrap.psm1') -Force
Install-ClaudexTeam -RepoRoot $PSScriptRoot -AuthMode $AuthMode -AcceptProviderTermsRisk:$AcceptProviderTermsRisk -SkipToolInstall:$SkipToolInstall -SkipAuth:$SkipAuth -SkipVerification:$SkipVerification -Reauth:$Reauth -DryRun:$DryRun -Port $Port
