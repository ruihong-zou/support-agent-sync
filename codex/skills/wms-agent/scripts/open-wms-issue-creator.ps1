param(
    [string]$SupportRoot = $env:WMS_SUPPORT_ROOT,

    [string]$CreatorScript,

    [switch]$WaitForCreation,

    [int]$TimeoutSeconds = 600
)

$ErrorActionPreference = 'Stop'

function Resolve-WmsSupportRoot {
    param([string]$Root)

    if (-not [string]::IsNullOrWhiteSpace($Root)) {
        return $Root
    }

    if (-not [string]::IsNullOrWhiteSpace($env:SUPPORT_LOG_ROOT)) {
        return (Join-Path $env:SUPPORT_LOG_ROOT 'WMS_SUPPORT')
    }

    $legacyRoot = 'D:\LOGS\WMS_SUPPORT'
    if (Test-Path -LiteralPath $legacyRoot) {
        return $legacyRoot
    }

    return (Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'LOGS\WMS_SUPPORT')
}

$supportRoot = Resolve-WmsSupportRoot -Root $SupportRoot
$creator = if ([string]::IsNullOrWhiteSpace($CreatorScript)) {
    Join-Path $supportRoot 'scripts\new-wms-issue-gui.ps1'
}
else {
    $CreatorScript
}
$statePath = Join-Path $supportRoot 'CURRENT_ISSUE_PATH.txt'

if (-not (Test-Path -LiteralPath $creator)) {
    throw "WMS issue creator not found: $creator. Set WMS_SUPPORT_ROOT or SUPPORT_LOG_ROOT, or copy the WMS_SUPPORT runtime folder to this path."
}

$startedAt = Get-Date
$process = Start-Process -FilePath powershell.exe -ArgumentList @(
    '-NoProfile',
    '-STA',
    '-ExecutionPolicy',
    'Bypass',
    '-File',
    $creator
) -PassThru

if (-not $WaitForCreation) {
    Write-Output "WMS issue creator launched: $creator"
    return
}

$deadline = (Get-Date).AddSeconds($TimeoutSeconds)
while ((Get-Date) -lt $deadline) {
    if (Test-Path -LiteralPath $statePath) {
        $stateItem = Get-Item -LiteralPath $statePath
        if ($stateItem.LastWriteTime -ge $startedAt) {
            $issuePath = (Get-Content -LiteralPath $statePath -Raw).Trim()
            if ($issuePath -and (Test-Path -LiteralPath $issuePath)) {
                Set-Location -LiteralPath $issuePath
                Write-Output "ISSUE_PATH:$issuePath"
                Write-Output "ACTIVE_ISSUE_PATH:$issuePath"
                Write-Output "PWD:$((Get-Location).Path)"
                return
            }
        }
    }

    if ($process.HasExited -and -not (Test-Path -LiteralPath $statePath)) {
        break
    }

    Start-Sleep -Seconds 1
}

Write-Warning "Timed out waiting for a new WMS issue folder. Create the issue in the GUI, then read $statePath."
