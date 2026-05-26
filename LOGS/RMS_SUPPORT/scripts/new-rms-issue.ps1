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
$rmsRoot = Split-Path -Parent $scriptRoot
$commonScript = Join-Path (Split-Path -Parent $rmsRoot) 'ISSUE_CREATOR_COMMON\New-SupportIssue.ps1'

$invokeArgs = @{
    Domain    = 'RMS'
    Root      = $rmsRoot
    Project   = $Project
    Issue     = $Issue
    NextSteps = @(
        'Put logs into 01_logs'
        'Put SQL/table info into 02_database'
        'Put config/map info into 03_config_map'
        'Put code refs into 04_code_refs'
    )
}
if ($Force) {
    $invokeArgs['Force'] = $true
}

& $commonScript @invokeArgs
