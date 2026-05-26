param(
    [string]$RepoPath,

    [string]$CodexHome = $env:CODEX_HOME,

    [string]$SupportLogRoot = $env:SUPPORT_LOG_ROOT,

    [switch]$SkipIssues,

    [switch]$IncludeRawEvidence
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

function Resolve-DefaultRepoPath {
    param([string]$Path)

    if (-not [string]::IsNullOrWhiteSpace($Path)) {
        return $Path
    }

    return (Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'GitHub\support-agent-sync')
}

function Copy-Replace {
    param(
        [Parameter(Mandatory = $true)][string]$Source,
        [Parameter(Mandatory = $true)][string]$Destination
    )

    if (-not (Test-Path -LiteralPath $Source)) {
        Write-Warning "Skipping missing path: $Source"
        return
    }

    if ((Get-Item -LiteralPath $Source).PSIsContainer) {
        New-Item -ItemType Directory -Force -Path $Destination | Out-Null
        & robocopy $Source $Destination /MIR /R:1 /W:1 /NFL /NDL /NJH /NJS /NP /XD .git .venv __pycache__ node_modules | Out-Null
        $exitCode = $LASTEXITCODE
        if ($exitCode -ge 8) {
            throw "robocopy failed with exit code $exitCode while copying '$Source' to '$Destination'"
        }
        return
    }

    $parent = Split-Path -Parent $Destination
    if ($parent -and -not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Force -Path $parent | Out-Null
    }

    Copy-Item -LiteralPath $Source -Destination $Destination -Force
}

function Copy-FileIfSmallEnough {
    param(
        [Parameter(Mandatory = $true)][System.IO.FileInfo]$File,
        [Parameter(Mandatory = $true)][string]$SourceRoot,
        [Parameter(Mandatory = $true)][string]$DestinationRoot,
        [long]$MaxBytes = 50MB
    )

    if ($File.Length -gt $MaxBytes) {
        return
    }

    $relativePath = $File.FullName.Substring($SourceRoot.Length).TrimStart('\')
    $destination = Join-Path $DestinationRoot $relativePath
    $parent = Split-Path -Parent $destination
    if ($parent -and -not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Force -Path $parent | Out-Null
    }

    Copy-Item -LiteralPath $File.FullName -Destination $destination -Force
}

function Remove-PathRobust {
    param([Parameter(Mandatory = $true)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path)) {
        return
    }

    try {
        Remove-Item -LiteralPath $Path -Recurse -Force -ErrorAction Stop
        return
    }
    catch {
        $emptyDir = Join-Path ([System.IO.Path]::GetTempPath()) ('empty-dir-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Force -Path $emptyDir | Out-Null
        try {
            & robocopy $emptyDir $Path /MIR /R:1 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null
            if (Test-Path -LiteralPath $Path) {
                Remove-Item -LiteralPath $Path -Recurse -Force -ErrorAction SilentlyContinue
            }
            if (Test-Path -LiteralPath $Path) {
                [System.IO.Directory]::Delete(('\\?\' + $Path), $true)
            }
        }
        finally {
            if (Test-Path -LiteralPath $emptyDir) {
                Remove-Item -LiteralPath $emptyDir -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }
}

function Copy-IssueHistoryForGit {
    param(
        [Parameter(Mandatory = $true)][string]$Source,
        [Parameter(Mandatory = $true)][string]$Destination
    )

    if (-not (Test-Path -LiteralPath $Source)) {
        Write-Warning "Skipping missing path: $Source"
        return
    }

    Remove-PathRobust -Path $Destination
    New-Item -ItemType Directory -Force -Path $Destination | Out-Null

    $allowedRootFiles = @('README.md', 'ISSUE_META.md')
    $allowedDirs = @(
        '02_database',
        '03_config_map',
        '03_interfaces',
        '04_master_data_rules',
        '05_case',
        '06_exports'
    )
    $allowedExtensions = @('.md', '.txt', '.sql', '.json', '.csv', '.xlsx', '.docx', '.png', '.jpg', '.jpeg')

    foreach ($issueDir in Get-ChildItem -LiteralPath $Source -Force -Directory -ErrorAction SilentlyContinue) {
        $targetIssueDir = Join-Path $Destination $issueDir.Name
        New-Item -ItemType Directory -Force -Path $targetIssueDir | Out-Null

        foreach ($fileName in $allowedRootFiles) {
            $sourceFile = Join-Path $issueDir.FullName $fileName
            if (Test-Path -LiteralPath $sourceFile) {
                Copy-Item -LiteralPath $sourceFile -Destination (Join-Path $targetIssueDir $fileName) -Force
            }
        }

        foreach ($dirName in $allowedDirs) {
            $sourceDir = Join-Path $issueDir.FullName $dirName
            if (-not (Test-Path -LiteralPath $sourceDir)) {
                continue
            }

            $targetDir = Join-Path $targetIssueDir $dirName
            New-Item -ItemType Directory -Force -Path $targetDir | Out-Null

            Get-ChildItem -LiteralPath $sourceDir -Recurse -Force -File -ErrorAction SilentlyContinue |
                Where-Object { $allowedExtensions -contains $_.Extension.ToLowerInvariant() } |
                ForEach-Object {
                    Copy-FileIfSmallEnough -File $_ -SourceRoot $sourceDir -DestinationRoot $targetDir
                }
        }
    }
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

$repoRoot = Resolve-DefaultRepoPath -Path $RepoPath
$codexHomePath = Resolve-DefaultCodexHome -Path $CodexHome
$supportRootPath = Resolve-DefaultSupportLogRoot -Path $SupportLogRoot

if (-not (Test-Path -LiteralPath $repoRoot)) {
    throw "RepoPath does not exist: $repoRoot. Clone ruihong.zou/support-agent-sync with GitHub Desktop first, or pass -RepoPath with the actual local repository path."
}

if (-not (Test-Path -LiteralPath (Join-Path $repoRoot '.git'))) {
    Write-Warning "RepoPath exists but does not contain a .git folder. GitHub Desktop may not treat it as a repository: $repoRoot"
}

$skillsRoot = Join-Path $codexHomePath 'skills'
$targetSkillsRoot = Join-Path $repoRoot 'codex\skills'

foreach ($skill in @('wms-agent', 'rms-support-agent', 'rms-technical-support')) {
    $source = Join-Path $skillsRoot $skill
    if (-not (Test-Path -LiteralPath $source)) {
        throw "Required skill not found: $source"
    }
    Copy-Replace -Source $source -Destination (Join-Path $targetSkillsRoot $skill)
}

$targetLogsRoot = Join-Path $repoRoot 'LOGS'
Copy-Replace -Source (Join-Path $supportRootPath 'ISSUE_CREATOR_COMMON') -Destination (Join-Path $targetLogsRoot 'ISSUE_CREATOR_COMMON')
Copy-Replace -Source (Join-Path $supportRootPath 'gitlab_version_tool') -Destination (Join-Path $targetLogsRoot 'gitlab_version_tool')

foreach ($domain in @('WMS_SUPPORT', 'RMS_SUPPORT')) {
    $sourceRoot = Join-Path $supportRootPath $domain
    $targetRoot = Join-Path $targetLogsRoot $domain

    Copy-Replace -Source (Join-Path $sourceRoot 'scripts') -Destination (Join-Path $targetRoot 'scripts')
    Copy-Replace -Source (Join-Path $sourceRoot 'TEMPLATES') -Destination (Join-Path $targetRoot 'TEMPLATES')

    if (-not $SkipIssues) {
        if ($IncludeRawEvidence) {
            Copy-Replace -Source (Join-Path $sourceRoot 'ISSUES') -Destination (Join-Path $targetRoot 'ISSUES')
        }
        else {
            Copy-IssueHistoryForGit -Source (Join-Path $sourceRoot 'ISSUES') -Destination (Join-Path $targetRoot 'ISSUES')
        }
    }
}

Remove-RuntimeNoise -Root $repoRoot

$gitignorePath = Join-Path $repoRoot '.gitignore'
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

$readmePath = Join-Path $repoRoot 'README.md'
if (-not (Test-Path -LiteralPath $readmePath)) {
    @'
# support-agent-sync

This private repository stores the local Codex WMS/RMS support agents, reusable skill memory, issue creator templates, and lightweight issue history.

By default, Windows export excludes raw logs, inbox dumps, expanded source trees, and files larger than 50 MB so GitHub Desktop can push the repository reliably.

Windows export into this repository:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE\.codex\skills\rms-support-agent\scripts\export-support-agents-to-local-repo.ps1"
```

macOS install from this repository after GitHub Desktop pull:

```bash
bash ./install-support-agents-from-local-repo.sh --set-user-environment
```

Restart Codex after installing or pulling changes.
'@ | Set-Content -LiteralPath $readmePath -Encoding UTF8
}

$macInstallPath = Join-Path $repoRoot 'install-support-agents-from-local-repo.sh'
if (-not (Test-Path -LiteralPath $macInstallPath)) {
    @'
#!/usr/bin/env bash
set -euo pipefail

CODEX_HOME_VALUE="${CODEX_HOME:-$HOME/.codex}"
SUPPORT_LOG_ROOT_VALUE="${SUPPORT_LOG_ROOT:-$HOME/Documents/LOGS}"
SET_USER_ENV=0

while [ "$#" -gt 0 ]; do
  case "$1" in
    --codex-home)
      CODEX_HOME_VALUE="${2:-}"
      shift 2
      ;;
    --support-log-root)
      SUPPORT_LOG_ROOT_VALUE="${2:-}"
      shift 2
      ;;
    --set-user-environment)
      SET_USER_ENV=1
      shift
      ;;
    -h|--help)
      echo "Usage: bash install-support-agents-from-local-repo.sh [--codex-home PATH] [--support-log-root PATH] [--set-user-environment]"
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      exit 2
      ;;
  esac
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SOURCE_SKILLS="$SCRIPT_DIR/codex/skills"
SOURCE_LOGS="$SCRIPT_DIR/LOGS"

if [ ! -d "$SOURCE_SKILLS" ]; then
  echo "Repository skills folder not found: $SOURCE_SKILLS" >&2
  exit 1
fi

mkdir -p "$CODEX_HOME_VALUE/skills"
cp -R "$SOURCE_SKILLS"/. "$CODEX_HOME_VALUE/skills"/

if [ -d "$SOURCE_LOGS" ]; then
  mkdir -p "$SUPPORT_LOG_ROOT_VALUE"
  cp -R "$SOURCE_LOGS"/. "$SUPPORT_LOG_ROOT_VALUE"/
fi

find "$CODEX_HOME_VALUE/skills" -path "*/scripts/*.sh" -type f -exec chmod +x {} \; 2>/dev/null || true
find "$SUPPORT_LOG_ROOT_VALUE" \( -name "*.sh" -o -name "*.command" \) -type f -exec chmod +x {} \; 2>/dev/null || true

if [ "$SET_USER_ENV" -eq 1 ]; then
  ENV_FILE="$HOME/.codex/support-agent-env.sh"
  mkdir -p "$HOME/.codex"
  cat > "$ENV_FILE" <<EOF
export CODEX_HOME="$CODEX_HOME_VALUE"
export SUPPORT_LOG_ROOT="$SUPPORT_LOG_ROOT_VALUE"
EOF

  for profile in "$HOME/.zshrc" "$HOME/.bash_profile"; do
    touch "$profile"
    if ! grep -q 'support-agent-env.sh' "$profile"; then
      {
        echo ''
        echo '# Codex support agent environment'
        echo '[ -f "$HOME/.codex/support-agent-env.sh" ] && . "$HOME/.codex/support-agent-env.sh"'
      } >> "$profile"
    fi
  done

  if command -v launchctl >/dev/null 2>&1; then
    launchctl setenv CODEX_HOME "$CODEX_HOME_VALUE" 2>/dev/null || true
    launchctl setenv SUPPORT_LOG_ROOT "$SUPPORT_LOG_ROOT_VALUE" 2>/dev/null || true
  fi
fi

echo "Installed skills to: $CODEX_HOME_VALUE/skills"
echo "Installed support runtime to: $SUPPORT_LOG_ROOT_VALUE"
echo "Restart Codex before testing."
'@ | Set-Content -LiteralPath $macInstallPath -Encoding UTF8
}

$windowsInstallPath = Join-Path $repoRoot 'install-support-agents-from-local-repo.ps1'
if (-not (Test-Path -LiteralPath $windowsInstallPath)) {
    @'
param(
    [string]$CodexHome = $env:CODEX_HOME,
    [string]$SupportLogRoot = $env:SUPPORT_LOG_ROOT,
    [switch]$SetUserEnvironment
)

$ErrorActionPreference = 'Stop'

if ([string]::IsNullOrWhiteSpace($CodexHome)) {
    $CodexHome = Join-Path $HOME '.codex'
}
if ([string]::IsNullOrWhiteSpace($SupportLogRoot)) {
    if (Test-Path -LiteralPath 'D:\') {
        $SupportLogRoot = 'D:\LOGS'
    }
    else {
        $SupportLogRoot = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'LOGS'
    }
}

$repoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$sourceSkills = Join-Path $repoRoot 'codex\skills'
$sourceLogs = Join-Path $repoRoot 'LOGS'

if (-not (Test-Path -LiteralPath $sourceSkills)) {
    throw "Repository skills folder not found: $sourceSkills"
}

New-Item -ItemType Directory -Force -Path (Join-Path $CodexHome 'skills') | Out-Null
Get-ChildItem -LiteralPath $sourceSkills | Copy-Item -Destination (Join-Path $CodexHome 'skills') -Recurse -Force

if (Test-Path -LiteralPath $sourceLogs) {
    New-Item -ItemType Directory -Force -Path $SupportLogRoot | Out-Null
    Get-ChildItem -LiteralPath $sourceLogs | Copy-Item -Destination $SupportLogRoot -Recurse -Force
}

if ($SetUserEnvironment) {
    [Environment]::SetEnvironmentVariable('CODEX_HOME', $CodexHome, 'User')
    [Environment]::SetEnvironmentVariable('SUPPORT_LOG_ROOT', $SupportLogRoot, 'User')
}

Write-Output "Installed skills to: $CodexHome\skills"
Write-Output "Installed support runtime to: $SupportLogRoot"
Write-Output 'Restart Codex before testing.'
'@ | Set-Content -LiteralPath $windowsInstallPath -Encoding UTF8
}

Write-Output "EXPORTED_TO_REPO:$repoRoot"
Write-Output 'Open GitHub Desktop, review the changed files, then Commit and Push.'
