param(
    [Parameter(Mandatory = $true)]
    [string]$Project,

    [Parameter(Mandatory = $true)]
    [string]$Issue,

    [switch]$Force
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$scriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$wmsRoot = Split-Path -Parent $scriptRoot
$commonScript = Join-Path (Split-Path -Parent $wmsRoot) 'ISSUE_CREATOR_COMMON\New-SupportIssue.ps1'

$invokeArgs = @{
    Domain    = 'WMS'
    Root      = $wmsRoot
    Project   = $Project
    Issue     = $Issue
    NextSteps = @(
        'Put logs into 01_logs'
        'Put SQL/table info into 02_database'
        'Put interface payloads into 03_interfaces'
        'Put strategy/master data notes into 04_master_data_rules'
        'Write RCA into 05_case\CASE.md'
        'Put project source code or code refs into 07_code_refs if code analysis is needed'
    )
}
if ($Force) {
    $invokeArgs['Force'] = $true
}

& $commonScript @invokeArgs
