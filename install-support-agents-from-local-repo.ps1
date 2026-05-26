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
