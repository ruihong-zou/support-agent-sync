Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$scriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$wmsRoot = Split-Path -Parent $scriptRoot
$commonGui = Join-Path (Split-Path -Parent $wmsRoot) 'ISSUE_CREATOR_COMMON\SupportIssueCreatorGui.ps1'

& $commonGui `
    -Domain 'WMS' `
    -Root $wmsRoot `
    -NewIssueScript (Join-Path $scriptRoot 'new-wms-issue.ps1') `
    -DefaultProject 'HK_PNS' `
    -ExampleIssue 'P260414-0013_system-slow' `
    -TemplateFolderHint 'WMS_SUPPORT\ISSUES\<projectlabel_issuename>'
