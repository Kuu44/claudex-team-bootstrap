$ErrorActionPreference = 'Stop'
$rawInput = [Console]::In.ReadToEnd()
$hookInput = if ($rawInput) { $rawInput | ConvertFrom-Json } else { $null }
$agentType = if ($hookInput.tool_input.subagent_type) { [string]$hookInput.tool_input.subagent_type } else { '' }
if ($agentType -notmatch '^claudex-(luna|terra|sol|haiku|sonnet|opus|fable)-(low|medium|high|xhigh|max)$') { exit 0 }
$updatedInput = [ordered]@{}
foreach ($property in $hookInput.tool_input.PSObject.Properties) {
  if ($property.Name -ne 'model') { $updatedInput[$property.Name] = $property.Value }
}
[pscustomobject]@{
  hookSpecificOutput=[pscustomobject]@{
    hookEventName='PreToolUse';permissionDecision='allow'
    permissionDecisionReason="Removed the per-call model override so $agentType uses its verified provider-qualified frontmatter."
    updatedInput=[pscustomobject]$updatedInput
  }
} | ConvertTo-Json -Compress -Depth 12
exit 0
