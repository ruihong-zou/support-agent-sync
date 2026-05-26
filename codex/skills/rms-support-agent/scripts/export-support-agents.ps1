param(
    [string]$OutputPath,

    [string]$CodexHome = $env:CODEX_HOME,

    [string]$SupportLogRoot = $env:SUPPORT_LOG_ROOT,

    [switch]$IncludeIssues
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

    Copy-Item -LiteralPath $Source -Destination $Destination -Recurse -Force
}

$codexHomePath = Resolve-DefaultCodexHome -Path $CodexHome
$supportRootPath = Resolve-DefaultSupportLogRoot -Path $SupportLogRoot

if ([string]::IsNullOrWhiteSpace($OutputPath)) {
    $fileName = 'support-agents-portable-{0}.zip' -f (Get-Date -Format 'yyyyMMdd-HHmmss')
    $OutputPath = Join-Path (Get-Location) $fileName
}

$skillsRoot = Join-Path $codexHomePath 'skills'
$requiredSkills = @(
    'wms-agent',
    'rms-support-agent',
    'rms-technical-support'
)

foreach ($skill in $requiredSkills) {
    $skillPath = Join-Path $skillsRoot $skill
    if (-not (Test-Path -LiteralPath $skillPath)) {
        throw "Required skill not found: $skillPath"
    }
}

$tempRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('support-agent-migration-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $tempRoot | Out-Null

try {
    $packageCodexSkills = Join-Path $tempRoot 'codex\skills'
    New-Item -ItemType Directory -Force -Path $packageCodexSkills | Out-Null

    foreach ($skill in $requiredSkills) {
        Copy-IfExists -Source (Join-Path $skillsRoot $skill) -Destination (Join-Path $packageCodexSkills $skill)
    }

    $packageLogs = Join-Path $tempRoot 'LOGS'
    Copy-IfExists -Source (Join-Path $supportRootPath 'ISSUE_CREATOR_COMMON') -Destination (Join-Path $packageLogs 'ISSUE_CREATOR_COMMON')
    Copy-IfExists -Source (Join-Path $supportRootPath 'gitlab_version_tool') -Destination (Join-Path $packageLogs 'gitlab_version_tool')
    foreach ($runtimeFolder in @(
        (Join-Path $packageLogs 'gitlab_version_tool\.venv'),
        (Join-Path $packageLogs 'gitlab_version_tool\__pycache__')
    )) {
        if (Test-Path -LiteralPath $runtimeFolder) {
            Remove-Item -LiteralPath $runtimeFolder -Recurse -Force
        }
    }

    foreach ($domain in @('WMS_SUPPORT', 'RMS_SUPPORT')) {
        $sourceRoot = Join-Path $supportRootPath $domain
        $targetRoot = Join-Path $packageLogs $domain

        Copy-IfExists -Source (Join-Path $sourceRoot 'scripts') -Destination (Join-Path $targetRoot 'scripts')
        Copy-IfExists -Source (Join-Path $sourceRoot 'TEMPLATES') -Destination (Join-Path $targetRoot 'TEMPLATES')

        if ($IncludeIssues) {
            Copy-IfExists -Source (Join-Path $sourceRoot 'ISSUES') -Destination (Join-Path $targetRoot 'ISSUES')
        }
    }

    $installScript = @'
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

$packageRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$sourceSkills = Join-Path $packageRoot 'codex\skills'
$sourceLogs = Join-Path $packageRoot 'LOGS'

if (-not (Test-Path -LiteralPath $sourceSkills)) {
    throw "Package skills folder not found: $sourceSkills"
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
if ($SetUserEnvironment) {
    Write-Output 'User environment variables CODEX_HOME and SUPPORT_LOG_ROOT were set. Restart Codex before testing.'
}
'@
    Set-Content -LiteralPath (Join-Path $tempRoot 'install-support-agents.ps1') -Value $installScript -Encoding UTF8

    $installSh = @'
#!/usr/bin/env bash
set -euo pipefail

CODEX_HOME_VALUE="${CODEX_HOME:-$HOME/.codex}"
SUPPORT_LOG_ROOT_VALUE="${SUPPORT_LOG_ROOT:-$HOME/Documents/LOGS}"
SET_USER_ENV=0

usage() {
  cat <<'USAGE'
Usage:
  bash install-support-agents.sh [--codex-home PATH] [--support-log-root PATH] [--set-user-environment]

Installs support agents on macOS/Linux.
Defaults:
  Codex skills: ~/.codex/skills
  Support root: ~/Documents/LOGS
USAGE
}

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
      usage
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if [ -z "$CODEX_HOME_VALUE" ] || [ -z "$SUPPORT_LOG_ROOT_VALUE" ]; then
  echo "Codex home and support log root cannot be empty." >&2
  exit 2
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SOURCE_SKILLS="$SCRIPT_DIR/codex/skills"
SOURCE_LOGS="$SCRIPT_DIR/LOGS"

if [ ! -d "$SOURCE_SKILLS" ]; then
  echo "Package skills folder not found: $SOURCE_SKILLS" >&2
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
if [ "$SET_USER_ENV" -eq 1 ]; then
  echo "Shell environment was updated. On macOS, launchctl was also updated for GUI apps. Restart Codex before testing."
else
  echo "Restart Codex before testing."
fi
'@
    $installSh = $installSh -replace "`r`n", "`n"
    [System.IO.File]::WriteAllText(
        (Join-Path $tempRoot 'install-support-agents.sh'),
        $installSh,
        [System.Text.UTF8Encoding]::new($false)
    )

    $readme = @'
# Support Agent Migration Package

This package contains:

- `codex/skills/wms-agent`
- `codex/skills/rms-support-agent`
- `codex/skills/rms-technical-support`
- issue creator shared runtime under `LOGS/ISSUE_CREATOR_COMMON`
- GitLab version helper under `LOGS/gitlab_version_tool`
- WMS/RMS issue creator scripts and templates under `LOGS/WMS_SUPPORT` and `LOGS/RMS_SUPPORT`

Install on a new Windows device. If the device has a `D:` drive, this keeps the old layout:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\install-support-agents.ps1 -SupportLogRoot "D:\LOGS" -SetUserEnvironment
```

If the new device has only one drive, either omit `-SupportLogRoot` and let the installer use `%USERPROFILE%\Documents\LOGS`, or pass an explicit C-drive path:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\install-support-agents.ps1 -SetUserEnvironment
powershell -NoProfile -ExecutionPolicy Bypass -File .\install-support-agents.ps1 -SupportLogRoot "$env:USERPROFILE\Documents\LOGS" -SetUserEnvironment
```

Install on macOS:

```bash
bash ./install-support-agents.sh --set-user-environment
```

This installs skills to `~/.codex/skills` and support runtime files to `~/Documents/LOGS`. Restart Codex after installation so skill discovery is refreshed.

The installer also writes `~/.codex/support-agent-env.sh`; with `--set-user-environment` it updates shell profiles and `launchctl setenv` for macOS GUI apps.

macOS tool launchers after installation:

```bash
open "$HOME/Documents/LOGS/WMS_SUPPORT/scripts/launch-wms-issue-creator.command"
open "$HOME/Documents/LOGS/RMS_SUPPORT/scripts/launch-rms-issue-creator.command"
open "$HOME/Documents/LOGS/gitlab_version_tool/launch_gitlab_version_tool.command"
```

Restart Codex after installation so skill discovery and environment variables are refreshed.

After future updates on the main working device, double-click:

```text
%USERPROFILE%\.codex\skills\rms-support-agent\scripts\package-support-agents.vbs
```

It creates timestamped packages under:

```text
%USERPROFILE%\Documents\Codex\SupportAgentExports
```

Use `-IncludeIssues` when exporting only if you intentionally want to carry historical issue folders and logs.
'@
    Set-Content -LiteralPath (Join-Path $tempRoot 'INSTALL_SUPPORT_AGENTS.md') -Value $readme -Encoding UTF8

    $resolvedOutput = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputPath)
    $outputParent = Split-Path -Parent $resolvedOutput
    if ($outputParent -and -not (Test-Path -LiteralPath $outputParent)) {
        New-Item -ItemType Directory -Force -Path $outputParent | Out-Null
    }

    if (Test-Path -LiteralPath $resolvedOutput) {
        Remove-Item -LiteralPath $resolvedOutput -Force
    }

    Get-ChildItem -LiteralPath $tempRoot | Compress-Archive -DestinationPath $resolvedOutput -Force
    Write-Output "EXPORT_PATH:$resolvedOutput"
}
finally {
    if (Test-Path -LiteralPath $tempRoot) {
        Remove-Item -LiteralPath $tempRoot -Recurse -Force
    }
}
