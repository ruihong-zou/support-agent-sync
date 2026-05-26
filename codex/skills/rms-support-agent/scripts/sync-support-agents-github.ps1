param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('Push', 'Pull')]
    [string]$Mode,

    [string]$RepoUrl,

    [string]$Branch = 'main',

    [string]$WorkTreePath,

    [string]$CodexHome = $env:CODEX_HOME,

    [string]$SupportLogRoot = $env:SUPPORT_LOG_ROOT,

    [switch]$IncludeIssues,

    [switch]$SetUserEnvironment,

    [string]$CommitMessage
)

$ErrorActionPreference = 'Stop'

function Resolve-DefaultCodexHome {
    param([string]$Path)

    if (-not [string]::IsNullOrWhiteSpace($Path)) {
        return $Path
    }

    return (Join-Path $HOME '.codex')
}

function Resolve-DefaultSupportLogRoot {
    param([string]$Path)

    if (-not [string]::IsNullOrWhiteSpace($Path)) {
        return $Path
    }

    if (Test-Path -LiteralPath 'D:\LOGS') {
        return 'D:\LOGS'
    }

    return (Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'LOGS')
}

function Resolve-DefaultWorkTreePath {
    param([string]$Path)

    if (-not [string]::IsNullOrWhiteSpace($Path)) {
        return $Path
    }

    return (Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'Codex\SupportAgentGit')
}

function Require-Git {
    $git = Get-Command git -ErrorAction SilentlyContinue
    if (-not $git) {
        throw 'git was not found. Install Git for Windows first, then authenticate with GitHub using Git Credential Manager, GitHub CLI, or SSH.'
    }
}

function Invoke-Git {
    param(
        [Parameter(Mandatory = $true)][string[]]$Args,
        [string]$WorkingDirectory
    )

    if ($WorkingDirectory) {
        & git -C $WorkingDirectory @Args
    }
    else {
        & git @Args
    }

    if ($LASTEXITCODE -ne 0) {
        throw "git command failed: git $($Args -join ' ')"
    }
}

function Ensure-GitWorkTree {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [string]$RemoteUrl,
        [string]$TargetBranch
    )

    if (Test-Path -LiteralPath (Join-Path $Path '.git')) {
        Invoke-Git -WorkingDirectory $Path -Args @('fetch', 'origin')
        Invoke-Git -WorkingDirectory $Path -Args @('checkout', $TargetBranch)
        Invoke-Git -WorkingDirectory $Path -Args @('pull', '--ff-only', 'origin', $TargetBranch)
        return
    }

    if ([string]::IsNullOrWhiteSpace($RemoteUrl)) {
        throw 'RepoUrl is required when the local Git worktree does not already exist.'
    }

    $parent = Split-Path -Parent $Path
    if ($parent -and -not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Force -Path $parent | Out-Null
    }

    Invoke-Git -Args @('clone', $RemoteUrl, $Path)

    & git -C $Path rev-parse --verify "refs/remotes/origin/$TargetBranch" *> $null
    if ($LASTEXITCODE -eq 0) {
        Invoke-Git -WorkingDirectory $Path -Args @('checkout', $TargetBranch)
        Invoke-Git -WorkingDirectory $Path -Args @('pull', '--ff-only', 'origin', $TargetBranch)
    }
    else {
        Invoke-Git -WorkingDirectory $Path -Args @('checkout', '-B', $TargetBranch)
    }
}

function Copy-IfExists {
    param(
        [Parameter(Mandatory = $true)][string]$Source,
        [Parameter(Mandatory = $true)][string]$Destination
    )

    if (-not (Test-Path -LiteralPath $Source)) {
        Write-Warning "Skipping missing path: $Source"
        return
    }

    $parent = Split-Path -Parent $Destination
    if ($parent -and -not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Force -Path $parent | Out-Null
    }

    if (Test-Path -LiteralPath $Destination) {
        Remove-Item -LiteralPath $Destination -Recurse -Force
    }

    Copy-Item -LiteralPath $Source -Destination $Destination -Recurse -Force
}

function Copy-ChildrenIfExists {
    param(
        [Parameter(Mandatory = $true)][string]$Source,
        [Parameter(Mandatory = $true)][string]$Destination
    )

    if (-not (Test-Path -LiteralPath $Source)) {
        Write-Warning "Skipping missing path: $Source"
        return
    }

    New-Item -ItemType Directory -Force -Path $Destination | Out-Null
    Get-ChildItem -LiteralPath $Source | Copy-Item -Destination $Destination -Recurse -Force
}

function Remove-RuntimeNoise {
    param([Parameter(Mandatory = $true)][string]$Root)

    foreach ($path in @(
        (Join-Path $Root 'LOGS\gitlab_version_tool\.venv'),
        (Join-Path $Root 'LOGS\gitlab_version_tool\__pycache__')
    )) {
        if (Test-Path -LiteralPath $path) {
            Remove-Item -LiteralPath $path -Recurse -Force
        }
    }

    Get-ChildItem -LiteralPath $Root -Recurse -Force -Directory -Filter '__pycache__' -ErrorAction SilentlyContinue |
        Remove-Item -Recurse -Force
}

function Push-SupportState {
    param(
        [Parameter(Mandatory = $true)][string]$RepoRoot,
        [Parameter(Mandatory = $true)][string]$CodexHomePath,
        [Parameter(Mandatory = $true)][string]$SupportRootPath
    )

    $skillsRoot = Join-Path $CodexHomePath 'skills'
    $targetSkillsRoot = Join-Path $RepoRoot 'codex\skills'

    foreach ($skill in @('wms-agent', 'rms-support-agent', 'rms-technical-support')) {
        $source = Join-Path $skillsRoot $skill
        if (-not (Test-Path -LiteralPath $source)) {
            throw "Required skill not found: $source"
        }
        Copy-IfExists -Source $source -Destination (Join-Path $targetSkillsRoot $skill)
    }

    $targetLogsRoot = Join-Path $RepoRoot 'LOGS'
    Copy-IfExists -Source (Join-Path $SupportRootPath 'ISSUE_CREATOR_COMMON') -Destination (Join-Path $targetLogsRoot 'ISSUE_CREATOR_COMMON')
    Copy-IfExists -Source (Join-Path $SupportRootPath 'gitlab_version_tool') -Destination (Join-Path $targetLogsRoot 'gitlab_version_tool')

    foreach ($domain in @('WMS_SUPPORT', 'RMS_SUPPORT')) {
        $sourceRoot = Join-Path $SupportRootPath $domain
        $targetRoot = Join-Path $targetLogsRoot $domain

        Copy-IfExists -Source (Join-Path $sourceRoot 'scripts') -Destination (Join-Path $targetRoot 'scripts')
        Copy-IfExists -Source (Join-Path $sourceRoot 'TEMPLATES') -Destination (Join-Path $targetRoot 'TEMPLATES')

        if ($IncludeIssues) {
            Copy-IfExists -Source (Join-Path $sourceRoot 'ISSUES') -Destination (Join-Path $targetRoot 'ISSUES')
        }
    }

    Remove-RuntimeNoise -Root $RepoRoot

    $gitignorePath = Join-Path $RepoRoot '.gitignore'
    if (-not (Test-Path -LiteralPath $gitignorePath)) {
        @'
.DS_Store
._*
Thumbs.db
desktop.ini
*.tmp
*.bak
*.zip
*.7z
*.rar
*.lock
__pycache__/
.venv/
node_modules/
'@ | Set-Content -LiteralPath $gitignorePath -Encoding UTF8
    }

    Invoke-Git -WorkingDirectory $RepoRoot -Args @('add', '-A')
    $status = (& git -C $RepoRoot status --porcelain)
    if ([string]::IsNullOrWhiteSpace(($status -join "`n"))) {
        Write-Output 'NO_CHANGES'
        return
    }

    if ([string]::IsNullOrWhiteSpace($CommitMessage)) {
        $CommitMessage = 'Sync support agents and issue history'
    }

    Invoke-Git -WorkingDirectory $RepoRoot -Args @('commit', '-m', $CommitMessage)
    Invoke-Git -WorkingDirectory $RepoRoot -Args @('push', 'origin', $Branch)
    Write-Output "PUSHED:$RepoRoot"
}

function Pull-SupportState {
    param(
        [Parameter(Mandatory = $true)][string]$RepoRoot,
        [Parameter(Mandatory = $true)][string]$CodexHomePath,
        [Parameter(Mandatory = $true)][string]$SupportRootPath
    )

    $sourceSkills = Join-Path $RepoRoot 'codex\skills'
    $sourceLogs = Join-Path $RepoRoot 'LOGS'

    if (-not (Test-Path -LiteralPath $sourceSkills)) {
        throw "Repository skills folder not found: $sourceSkills"
    }

    New-Item -ItemType Directory -Force -Path (Join-Path $CodexHomePath 'skills') | Out-Null
    Copy-ChildrenIfExists -Source $sourceSkills -Destination (Join-Path $CodexHomePath 'skills')

    if (Test-Path -LiteralPath $sourceLogs) {
        New-Item -ItemType Directory -Force -Path $SupportRootPath | Out-Null
        Copy-ChildrenIfExists -Source $sourceLogs -Destination $SupportRootPath
    }

    if ($SetUserEnvironment) {
        [Environment]::SetEnvironmentVariable('CODEX_HOME', $CodexHomePath, 'User')
        [Environment]::SetEnvironmentVariable('SUPPORT_LOG_ROOT', $SupportRootPath, 'User')
    }

    Write-Output "PULLED_SKILLS:$CodexHomePath\skills"
    Write-Output "PULLED_SUPPORT_RUNTIME:$SupportRootPath"
    if ($SetUserEnvironment) {
        Write-Output 'User environment variables CODEX_HOME and SUPPORT_LOG_ROOT were set. Restart Codex before testing.'
    }
}

Require-Git

$codexHomePath = Resolve-DefaultCodexHome -Path $CodexHome
$supportRootPath = Resolve-DefaultSupportLogRoot -Path $SupportLogRoot
$workTree = Resolve-DefaultWorkTreePath -Path $WorkTreePath

Ensure-GitWorkTree -Path $workTree -RemoteUrl $RepoUrl -TargetBranch $Branch

if ($Mode -eq 'Push') {
    Push-SupportState -RepoRoot $workTree -CodexHomePath $codexHomePath -SupportRootPath $supportRootPath
}
else {
    Pull-SupportState -RepoRoot $workTree -CodexHomePath $codexHomePath -SupportRootPath $supportRootPath
}
