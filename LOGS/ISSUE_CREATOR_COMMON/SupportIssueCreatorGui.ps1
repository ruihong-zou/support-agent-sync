param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('RMS', 'WMS')]
    [string]$Domain,

    [Parameter(Mandatory = $true)]
    [string]$Root,

    [Parameter(Mandatory = $true)]
    [string]$NewIssueScript,

    [Parameter(Mandatory = $true)]
    [string]$DefaultProject,

    [Parameter(Mandatory = $true)]
    [string]$ExampleIssue,

    [Parameter(Mandatory = $true)]
    [string]$TemplateFolderHint
)

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if (-not (Test-Path -LiteralPath $NewIssueScript)) {
    throw "Script not found: $NewIssueScript"
}

function New-Label {
    param(
        [string]$Text,
        [int]$X,
        [int]$Y,
        [int]$Width = 150,
        [int]$Height = 24
    )

    $label = New-Object System.Windows.Forms.Label
    $label.Text = $Text
    $label.Location = New-Object System.Drawing.Point($X, $Y)
    $label.Size = New-Object System.Drawing.Size($Width, $Height)
    return $label
}

function Add-Result {
    param([string]$Message)
    $ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $resultBox.AppendText("[$ts] $Message`r`n")
}

function Set-ControlsBusy {
    param([bool]$Busy)
    $enabled = -not $Busy
    $createButton.Enabled = $enabled
    $openButton.Enabled = $enabled -and $script:lastIssuePath -and (Test-Path -LiteralPath $script:lastIssuePath)
    $form.Cursor = if ($Busy) { [System.Windows.Forms.Cursors]::WaitCursor } else { [System.Windows.Forms.Cursors]::Default }
    [System.Windows.Forms.Application]::DoEvents()
}

function Open-Inbox {
    if ($script:lastIssuePath -and (Test-Path -LiteralPath $script:lastIssuePath)) {
        $inboxPath = Join-Path $script:lastIssuePath '00_inbox'
        if (-not (Test-Path -LiteralPath $inboxPath)) {
            New-Item -ItemType Directory -Path $inboxPath -Force | Out-Null
        }
        Start-Process explorer.exe -ArgumentList ('"{0}"' -f $inboxPath)
        return
    }

    Add-Result 'No issue folder is available to open.'
}

$form = New-Object System.Windows.Forms.Form
$form.Text = "$Domain Issue Package Creator"
$form.StartPosition = 'CenterScreen'
$form.Size = New-Object System.Drawing.Size(860, 540)
$form.MinimumSize = New-Object System.Drawing.Size(860, 540)
$form.Font = New-Object System.Drawing.Font('Segoe UI', 10)

$form.Controls.Add((New-Label -Text 'Project Label' -X 20 -Y 20))

$projectText = New-Object System.Windows.Forms.TextBox
$projectText.Location = New-Object System.Drawing.Point(20, 45)
$projectText.Size = New-Object System.Drawing.Size(380, 32)
$projectText.Text = $DefaultProject
$form.Controls.Add($projectText)

$form.Controls.Add((New-Label -Text 'Issue Name / Ticket' -X 20 -Y 90 -Width 180))

$issueText = New-Object System.Windows.Forms.TextBox
$issueText.Location = New-Object System.Drawing.Point(20, 115)
$issueText.Size = New-Object System.Drawing.Size(780, 32)
$form.Controls.Add($issueText)

$issueHint = New-Label -Text "Example issue input: $ExampleIssue (final folder: ProjectLabel_issuename)" -X 20 -Y 148 -Width 720 -Height 20
$issueHint.ForeColor = [System.Drawing.Color]::DimGray
$form.Controls.Add($issueHint)

$forceCheck = New-Object System.Windows.Forms.CheckBox
$forceCheck.Text = 'Overwrite template files if target folder already exists (-Force)'
$forceCheck.Location = New-Object System.Drawing.Point(20, 176)
$forceCheck.Size = New-Object System.Drawing.Size(520, 30)
$form.Controls.Add($forceCheck)

$createButton = New-Object System.Windows.Forms.Button
$createButton.Text = 'Create Issue Package'
$createButton.Location = New-Object System.Drawing.Point(20, 215)
$createButton.Size = New-Object System.Drawing.Size(200, 40)
$form.Controls.Add($createButton)

$openButton = New-Object System.Windows.Forms.Button
$openButton.Text = 'Open 00_inbox'
$openButton.Location = New-Object System.Drawing.Point(230, 215)
$openButton.Size = New-Object System.Drawing.Size(170, 40)
$openButton.Enabled = $false
$form.Controls.Add($openButton)

$form.Controls.Add((New-Label -Text 'Result Log' -X 20 -Y 270 -Width 120))

$resultBox = New-Object System.Windows.Forms.TextBox
$resultBox.Location = New-Object System.Drawing.Point(20, 305)
$resultBox.Size = New-Object System.Drawing.Size(800, 200)
$resultBox.Multiline = $true
$resultBox.ScrollBars = 'Vertical'
$resultBox.ReadOnly = $true
$form.Controls.Add($resultBox)

$script:lastIssuePath = $null

$createButton.Add_Click({
    try {
        Set-ControlsBusy $true
        $project = $projectText.Text.Trim()
        $issue = $issueText.Text.Trim()

        if ([string]::IsNullOrWhiteSpace($project)) {
            throw 'Project label is required.'
        }
        if ([string]::IsNullOrWhiteSpace($issue)) {
            throw 'Issue name is required.'
        }

        $invokeArgs = @{
            Project = $project
            Issue   = $issue
        }
        if ($forceCheck.Checked) {
            $invokeArgs['Force'] = $true
        }

        $output = & $NewIssueScript @invokeArgs 2>&1
        foreach ($line in $output) {
            Add-Result "$line"
        }

        $pathLine = $output | Where-Object { "$_" -like 'ISSUE_PATH:*' } | Select-Object -Last 1
        if ($pathLine) {
            $script:lastIssuePath = ("$pathLine").Substring(11)
            $openButton.Enabled = (Test-Path -LiteralPath $script:lastIssuePath)
            Add-Result "Issue package created: $script:lastIssuePath"
            Add-Result 'Active issue path saved for the current Codex conversation.'
            Open-Inbox
        }
    }
    catch {
        Add-Result ("ERROR: " + $_.Exception.Message)
        [System.Windows.Forms.MessageBox]::Show(
            $_.Exception.Message,
            'Create Issue Package Failed',
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Error
        ) | Out-Null
    }
    finally {
        Set-ControlsBusy $false
    }
})

$openButton.Add_Click({ Open-Inbox })

Add-Result "Ready. Root: $Root"
Add-Result "Issue folders will be created under $TemplateFolderHint"
[void]$form.ShowDialog()
