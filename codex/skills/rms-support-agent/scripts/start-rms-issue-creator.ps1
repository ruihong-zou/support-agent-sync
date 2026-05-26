param(
    [string]$SupportRoot = $env:RMS_SUPPORT_ROOT,

    [string]$CreatorScript,

    [switch]$WaitForCreation,

    [int]$TimeoutSeconds = 600
)

$ErrorActionPreference = "Stop"

function Resolve-RmsSupportRoot {
    param([string]$Root)

    if (-not [string]::IsNullOrWhiteSpace($Root)) {
        return $Root
    }

    if (-not [string]::IsNullOrWhiteSpace($env:SUPPORT_LOG_ROOT)) {
        return (Join-Path $env:SUPPORT_LOG_ROOT 'RMS_SUPPORT')
    }

    $legacyRoot = 'D:\LOGS\RMS_SUPPORT'
    if (Test-Path -LiteralPath $legacyRoot) {
        return $legacyRoot
    }

    return (Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'LOGS\RMS_SUPPORT')
}

$supportRoot = Resolve-RmsSupportRoot -Root $SupportRoot
$creatorScriptPath = if ([string]::IsNullOrWhiteSpace($CreatorScript)) {
    Join-Path $supportRoot 'scripts\new-rms-issue-gui.ps1'
}
else {
    $CreatorScript
}

if (-not (Test-Path -LiteralPath $creatorScriptPath)) {
    throw "RMS issue creator script not found: $creatorScriptPath. Set RMS_SUPPORT_ROOT or SUPPORT_LOG_ROOT, or copy the RMS_SUPPORT runtime folder to this path."
}

$powershell = (Get-Command powershell.exe -ErrorAction Stop).Source
$argumentList = @(
    "-NoProfile",
    "-STA",
    "-ExecutionPolicy",
    "Bypass",
    "-File",
    $creatorScriptPath
)

$statePath = Join-Path $supportRoot 'CURRENT_ISSUE_PATH.txt'
$startedAt = Get-Date
$process = Start-Process -FilePath $powershell -ArgumentList $argumentList -WindowStyle Normal -PassThru

Write-Output "RMS issue creator launched: $creatorScriptPath"

if (-not $WaitForCreation) {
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

Write-Warning "Timed out waiting for a new RMS issue folder. Create the issue in the GUI, then read $statePath."
