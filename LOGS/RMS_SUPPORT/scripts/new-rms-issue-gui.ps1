Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$scriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$rmsRoot = Split-Path -Parent $scriptRoot
$commonGui = Join-Path (Split-Path -Parent $rmsRoot) 'ISSUE_CREATOR_COMMON\SupportIssueCreatorGui.ps1'

& $commonGui `
    -Domain 'RMS' `
    -Root $rmsRoot `
    -NewIssueScript (Join-Path $scriptRoot 'new-rms-issue.ps1') `
    -DefaultProject 'US_LOCKPORT' `
    -ExampleIssue 'P260411-0006_robot-idle-not-executing' `
    -TemplateFolderHint 'RMS_SUPPORT\ISSUES\<projectlabel_issuename>'
