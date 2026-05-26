param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('RMS', 'WMS')]
    [string]$Domain,

    [Parameter(Mandatory = $true)]
    [string]$Root,

    [Parameter(Mandatory = $true)]
    [string]$Project,

    [Parameter(Mandatory = $true)]
    [string]$Issue,

    [string[]]$NextSteps = @(),

    [switch]$Force
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Normalize-Name {
    param([Parameter(Mandatory = $true)][string]$Value)

    $clean = $Value.Trim()
    if ([string]::IsNullOrWhiteSpace($clean)) {
        throw 'Name cannot be empty.'
    }

    $clean = $clean -replace '[<>:"/\\|?*]', '_'
    $clean = $clean -replace '\s+', '_'
    $clean = $clean -replace '_{2,}', '_'
    $clean = $clean.Trim('_')

    if ([string]::IsNullOrWhiteSpace($clean)) {
        throw 'Name becomes empty after normalization.'
    }

    return $clean
}

function Normalize-ProjectLabel {
    param([Parameter(Mandatory = $true)][string]$ProjectName)

    $raw = Normalize-Name -Value $ProjectName
    switch -Regex ($raw) {
        '^合肥联合利华$' { return 'CN_合肥联合利华' }
        '^(SS_Lockport|SS_LOCKPORT)$' { return 'US_LOCKPORT' }
        default {
            if ($raw -match '^[A-Z]{2}_') { return $raw }
            if ($raw -match '[\u4e00-\u9fff]') { return "CN_$raw" }
            return $raw
        }
    }
}

function Write-CurrentIssueState {
    param(
        [Parameter(Mandatory = $true)][string]$IssuePath,
        [Parameter(Mandatory = $true)][string]$IssueFolder,
        [Parameter(Mandatory = $true)][string]$ProjectLabel,
        [Parameter(Mandatory = $true)][string]$IssueInput
    )

    $updatedAt = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    Set-Content -LiteralPath (Join-Path $Root 'CURRENT_ISSUE_PATH.txt') -Value $IssuePath -Encoding UTF8

    [pscustomobject]@{
        domain        = $Domain
        issue_path    = $IssuePath
        issue_folder  = $IssueFolder
        project_label = $ProjectLabel
        issue_input   = $IssueInput
        updated_at    = $updatedAt
    } | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $Root 'CURRENT_ISSUE.json') -Encoding UTF8
}

if (-not (Test-Path -LiteralPath $Root)) {
    throw "Support root not found: $Root"
}

$templatePath = Join-Path $Root 'TEMPLATES\issue-package'
if (-not (Test-Path -LiteralPath $templatePath)) {
    throw "Template folder not found: $templatePath"
}

$projectLabel = Normalize-ProjectLabel -ProjectName $Project
$issueInput = $Issue.Trim()
if ([string]::IsNullOrWhiteSpace($issueInput)) {
    throw 'Issue description cannot be empty.'
}

$issuesRoot = Join-Path $Root 'ISSUES'
New-Item -ItemType Directory -Force -Path $issuesRoot | Out-Null

$issueFolder = Normalize-Name -Value ("{0}_{1}" -f $projectLabel, $issueInput)
$issueRoot = Join-Path $issuesRoot $issueFolder

if (Test-Path -LiteralPath $issueRoot) {
    if (-not $Force) {
        throw "Issue folder already exists: $issueRoot`nUse -Force to overwrite template files."
    }
}
else {
    New-Item -ItemType Directory -Path $issueRoot | Out-Null
}

Get-ChildItem -LiteralPath $templatePath -Force | ForEach-Object {
    Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $issueRoot $_.Name) -Recurse -Force
}

$metaContent = @(
    '# Issue Meta'
    ''
    "- Support domain: $Domain"
    "- Project label: $projectLabel"
    "- Issue input: $Issue"
    "- Issue folder: $issueFolder"
    "- Created at: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
)
Set-Content -LiteralPath (Join-Path $issueRoot 'ISSUE_META.md') -Value $metaContent -Encoding UTF8

Write-CurrentIssueState -IssuePath $issueRoot -IssueFolder $issueFolder -ProjectLabel $projectLabel -IssueInput $Issue

Write-Host "Created $Domain issue package:"
Write-Host "  $issueRoot"
Write-Host ''
Write-Host 'Next:'
for ($i = 0; $i -lt $NextSteps.Count; $i++) {
    Write-Host ("  {0}) {1}" -f ($i + 1), $NextSteps[$i])
}

Write-Output "ISSUE_PATH:$issueRoot"
Write-Output "ACTIVE_ISSUE_PATH:$issueRoot"
