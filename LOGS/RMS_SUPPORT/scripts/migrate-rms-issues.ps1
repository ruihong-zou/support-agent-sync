param(
    [string]$Root = 'D:\LOGS\RMS_SUPPORT'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$projectsRoot = Join-Path $Root 'PROJECTS'
$issuesRoot = Join-Path $Root 'ISSUES'

if (-not (Test-Path -LiteralPath $projectsRoot)) {
    throw "Old projects root not found: $projectsRoot"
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

function Get-IssueCategory {
    param([Parameter(Mandatory = $true)][string]$IssueFolderName)

    $name = $IssueFolderName.ToLowerInvariant()

    $pathKeywords = @('path', 'route', '路径', '无路径', 'not_connected', 'path_not_connected', '规划')
    $resourceKeywords = @('resource', 'swap', 'queue', 'elevator', 'allocation', '货位资源', 'no_enough', 'common')
    $execKeywords = @('idle', 'not-execute', 'not_execute', 'robot-stop', 'abnormal', '空闲', '不执行', '卡住', '停止', 'task')
    $callbackKeywords = @('callback', '接口', '回调', '通知', 'api', 'endpoint')

    if ($pathKeywords | Where-Object { $name.Contains($_) }) { return '01_路径规划' }
    if ($resourceKeywords | Where-Object { $name.Contains($_) }) { return '02_资源分配' }
    if ($execKeywords | Where-Object { $name.Contains($_) }) { return '03_任务执行' }
    if ($callbackKeywords | Where-Object { $name.Contains($_) }) { return '04_接口回调' }

    return '99_其他'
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

$projectCounter = @{}
$migrationMap = @()

foreach ($entry in $issueEntries) {
    $projectLabel = Normalize-ProjectLabel -Project $entry.Project
    $category = Get-IssueCategory -IssueFolderName $entry.IssueDir

    if (-not $projectCounter.ContainsKey($projectLabel)) {
        $projectCounter[$projectLabel] = 0
    }

    $categoryPath = Join-Path $issuesRoot $category
    New-Item -ItemType Directory -Force -Path $categoryPath | Out-Null

    do {
        $projectCounter[$projectLabel] += 1
        $newFolderName = "{0}_问题{1}" -f $projectLabel, $projectCounter[$projectLabel]
        $targetPath = Join-Path $categoryPath $newFolderName
    } while (Test-Path -LiteralPath $targetPath)

    Move-Item -LiteralPath $entry.FullPath -Destination $targetPath

    $migrationMap += [PSCustomObject]@{
        OldProject = $entry.Project
        OldIssueFolder = $entry.IssueDir
        OldPath = $entry.FullPath
        Category = $category
        NewFolder = $newFolderName
        NewPath = $targetPath
    }
}

$ts = Get-Date -Format 'yyyyMMdd_HHmmss'
$csvPath = Join-Path $issuesRoot "_migration_map_$ts.csv"
$mdPath = Join-Path $issuesRoot "_migration_map_$ts.md"
$migrationMap | Export-Csv -LiteralPath $csvPath -NoTypeInformation -Encoding UTF8

$mdLines = @()
$mdLines += '# RMS Issues Migration Map'
$mdLines += ''
$mdLines += "- Migrated at: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
$mdLines += "- Total issues: $($migrationMap.Count)"
$mdLines += ''
$mdLines += '| Old Project | Old Issue Folder | Category | New Folder | New Path |'
$mdLines += '|---|---|---|---|---|'
foreach ($row in $migrationMap) {
    $mdLines += "| $($row.OldProject) | $($row.OldIssueFolder) | $($row.Category) | $($row.NewFolder) | $($row.NewPath) |"
}
Set-Content -LiteralPath $mdPath -Value $mdLines -Encoding UTF8

# Clean old structure directories that are no longer used.
$cleanupDirs = @('PROJECTS','00_inbox','01_logs','02_database','03_config_map','04_code_refs','05_cases','06_exports','99_archive')
foreach ($dir in $cleanupDirs) {
    $target = Join-Path $Root $dir
    if (Test-Path -LiteralPath $target) {
        Remove-Item -LiteralPath $target -Recurse -Force
    }
}

Write-Host "Migration complete."
Write-Host "Issues root: $issuesRoot"
Write-Host "Map CSV: $csvPath"
Write-Host "Map MD:  $mdPath"
