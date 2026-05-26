param(
    [string]$Root = 'D:\LOGS\WMS_SUPPORT'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$projectsRoot = Join-Path $Root 'PROJECTS'
$issuesRoot = Join-Path $Root 'ISSUES'

if (-not (Test-Path -LiteralPath $projectsRoot)) {
    Write-Host "PROJECTS not found, nothing to migrate: $projectsRoot"
    exit 0
}

New-Item -ItemType Directory -Force -Path $issuesRoot | Out-Null

function Normalize-Name {
    param([Parameter(Mandatory = $true)][string]$Value)

    $clean = $Value.Trim()
    $clean = $clean -replace '[<>:"/\\|?*]', '_'
    $clean = $clean -replace '\s+', '_'
    $clean = $clean -replace '_{2,}', '_'
    $clean = $clean.Trim('_')
    if ([string]::IsNullOrWhiteSpace($clean)) {
        throw "Name becomes empty after normalization: $Value"
    }
    return $clean
}

function Normalize-ProjectLabel {
    param([Parameter(Mandatory = $true)][string]$Project)

    $raw = Normalize-Name -Value $Project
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

$issueEntries = @()
Get-ChildItem -LiteralPath $projectsRoot -Directory | ForEach-Object {
    $projectDir = $_
    $projectName = $projectDir.Name
    $issuesPath = Join-Path $projectDir.FullName '01_issues'
    if (Test-Path -LiteralPath $issuesPath) {
        Get-ChildItem -LiteralPath $issuesPath -Directory | ForEach-Object {
            $issueEntries += [PSCustomObject]@{
                Project  = $projectName
                IssueDir = $_.Name
                FullPath = $_.FullName
            }
        }
    }
}

$issueEntries = $issueEntries | Sort-Object Project, IssueDir
$migrationMap = @()

foreach ($entry in $issueEntries) {
    $projectLabel = Normalize-ProjectLabel -Project $entry.Project
    $baseFolder = Normalize-Name -Value ("{0}_{1}" -f $projectLabel, $entry.IssueDir)

    $targetPath = Join-Path $issuesRoot $baseFolder
    if (Test-Path -LiteralPath $targetPath) {
        $idx = 2
        do {
            $candidate = "{0}_dup{1}" -f $baseFolder, $idx
            $targetPath = Join-Path $issuesRoot $candidate
            $idx += 1
        } while (Test-Path -LiteralPath $targetPath)
    }

    Move-Item -LiteralPath $entry.FullPath -Destination $targetPath

    $migrationMap += [PSCustomObject]@{
        OldProject = $entry.Project
        OldIssueFolder = $entry.IssueDir
        OldPath = $entry.FullPath
        NewFolder = (Split-Path -Leaf $targetPath)
        NewPath = $targetPath
    }
}

$ts = Get-Date -Format 'yyyyMMdd_HHmmss'
$csvPath = Join-Path $issuesRoot "_migration_map_$ts.csv"
$mdPath = Join-Path $issuesRoot "_migration_map_$ts.md"
$migrationMap | Export-Csv -LiteralPath $csvPath -NoTypeInformation -Encoding UTF8

$mdLines = @()
$mdLines += '# WMS Issues Migration Map'
$mdLines += ''
$mdLines += "- Migrated at: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
$mdLines += "- Total issues: $($migrationMap.Count)"
$mdLines += ''
$mdLines += '| Old Project | Old Issue Folder | New Folder | New Path |'
$mdLines += '|---|---|---|---|'
foreach ($row in $migrationMap) {
    $mdLines += "| $($row.OldProject) | $($row.OldIssueFolder) | $($row.NewFolder) | $($row.NewPath) |"
}
Set-Content -LiteralPath $mdPath -Value $mdLines -Encoding UTF8

$cleanupDirs = @('PROJECTS','00_inbox','01_logs','02_database','03_interfaces','04_master_data_rules','05_cases','06_exports','99_archive')
foreach ($dir in $cleanupDirs) {
    $target = Join-Path $Root $dir
    if (Test-Path -LiteralPath $target) {
        Remove-Item -LiteralPath $target -Recurse -Force
    }
}

Write-Host 'Migration complete.'
Write-Host "Issues root: $issuesRoot"
Write-Host "Map CSV: $csvPath"
Write-Host "Map MD:  $mdPath"
