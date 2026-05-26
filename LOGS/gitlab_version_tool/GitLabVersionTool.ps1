Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

[System.Windows.Forms.Application]::EnableVisualStyles()
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$script:BaseUrl = "https://gitlab.geekplus.com"
$script:DefaultUsername = "ricky.zou"
$script:DefaultPassword = "123qweASD"
$script:ToolDir = Split-Path -Parent $PSCommandPath
$script:WorkspaceRoot = Split-Path -Parent $script:ToolDir
$script:DownloadRoot = Join-Path $script:WorkspaceRoot "logs\version"
$script:Session = $null
$script:CurrentProject = $null
$script:CurrentResults = @()
$script:Busy = $false

$script:ProjectChoices = [ordered]@{
    "RMS 后端 (system_rms/athena)" = @{
        Paths = @("system_rms/athena")
        OutputPrefix = "RMS_backend"
    }
    "RMS 前端 (system_rms/athena-fe)" = @{
        Paths = @("system_rms/athena-fe")
        OutputPrefix = "RMS_frontend"
    }
    "WMS 后端 (system/apollo)" = @{
        Paths = @("system/apollo")
        OutputPrefix = "WMS_backend"
    }
    "WMS 前端 (system/apollo-fe)" = @{
        Paths = @("system/apollo-fe")
        OutputPrefix = "WMS_frontend"
    }
    "Talos 后端 (systems/talos)" = @{
        Paths = @("systems/talos", "system/talos")
        OutputPrefix = "Talos_backend"
    }
    "Talos 前端 (system/talos-fe)" = @{
        Paths = @("system/talos-fe")
        OutputPrefix = "Talos_frontend"
    }
}

function Sanitize-Name {
    param([string]$Value)
    $cleaned = ($Value -replace '[^0-9A-Za-z._-]+', '_').Trim('_')
    if ([string]::IsNullOrWhiteSpace($cleaned)) {
        return "unknown"
    }
    return $cleaned
}

function Strip-Html {
    param([string]$Html)
    $text = $Html -replace '<[^>]+>', ' '
    $text = [System.Net.WebUtility]::HtmlDecode($text)
    return (($text -replace '\s+', ' ').Trim())
}

function Get-AttrValue {
    param(
        [string]$Tag,
        [string]$Name
    )
    $pattern = '(?i)\b' + [regex]::Escape($Name) + '\s*=\s*("([^"]*)"|''([^'']*)''|([^\s>]+))'
    $match = [regex]::Match($Tag, $pattern)
    if (-not $match.Success) {
        return ""
    }
    foreach ($idx in 2, 3, 4) {
        if ($match.Groups[$idx].Success) {
            return [System.Net.WebUtility]::HtmlDecode($match.Groups[$idx].Value)
        }
    }
    return ""
}

function Get-HiddenFields {
    param([string]$FormHtml)
    $fields = @{}
    $inputMatches = [regex]::Matches($FormHtml, '(?is)<input\b[^>]*>')
    foreach ($inputMatch in $inputMatches) {
        $tag = $inputMatch.Value
        $type = Get-AttrValue -Tag $tag -Name "type"
        if ($type -ne "hidden") {
            continue
        }
        $name = Get-AttrValue -Tag $tag -Name "name"
        if ([string]::IsNullOrWhiteSpace($name)) {
            continue
        }
        $fields[$name] = Get-AttrValue -Tag $tag -Name "value"
    }
    return $fields
}

function Extract-ErrorMessage {
    param([string]$Html)
    $match = [regex]::Match($Html, '(?is)<div[^>]+class="[^"]*gl-alert-body[^"]*"[^>]*>(.*?)</div>')
    if ($match.Success) {
        return Strip-Html $match.Groups[1].Value
    }
    return ""
}

function Get-RequiredHiddenFields {
    param(
        [string]$FormHtml,
        [string]$MissingTokenMessage
    )
    $fields = Get-HiddenFields $FormHtml
    if (-not $fields.ContainsKey("authenticity_token")) {
        throw $MissingTokenMessage
    }
    return $fields
}

function Assert-LoginSucceeded {
    param(
        [string]$ResponseHtml,
        [string]$FallbackMessage
    )
    if (Test-LoggedIn) {
        return
    }

    $reason = Extract-ErrorMessage $ResponseHtml
    if ([string]::IsNullOrWhiteSpace($reason)) {
        $reason = $FallbackMessage
    }
    throw $reason
}

function New-QueryString {
    param([hashtable]$Params)
    $pairs = $Params.GetEnumerator() | ForEach-Object {
        "{0}={1}" -f [System.Uri]::EscapeDataString([string]$_.Key), [System.Uri]::EscapeDataString([string]$_.Value)
    }
    return ($pairs -join "&")
}

function Ensure-DownloadRoot {
    if (-not (Test-Path $script:DownloadRoot)) {
        New-Item -ItemType Directory -Path $script:DownloadRoot -Force | Out-Null
    }
    return $script:DownloadRoot
}

function Get-ArchiveZipName {
    param([string]$ArchiveName)
    return "$(Sanitize-Name $ArchiveName).zip"
}

function Get-ExistingDownloads {
    param([string]$ZipName)
    $root = Ensure-DownloadRoot
    return @(Get-ChildItem -Path $root -Filter $ZipName -Recurse -File -ErrorAction SilentlyContinue)
}

function Format-FileList {
    param(
        [object[]]$Files,
        [int]$Limit = 8
    )
    $text = ($Files | Select-Object -First $Limit | ForEach-Object { $_.FullName }) -join "`n"
    if ($Files.Count -gt $Limit) {
        $text += "`n... 另有 $($Files.Count - $Limit) 个匹配文件"
    }
    return $text
}

function Set-SslMode {
    param([bool]$IgnoreSsl)
    if ($IgnoreSsl) {
        [System.Net.ServicePointManager]::ServerCertificateValidationCallback = { $true }
    }
    else {
        [System.Net.ServicePointManager]::ServerCertificateValidationCallback = $null
    }
}

function Invoke-GitLabRequest {
    param(
        [string]$Uri,
        [string]$Method = "Get",
        [hashtable]$Body = $null,
        [string]$OutFile = ""
    )

    $params = @{
        Uri = $Uri
        Method = $Method
        WebSession = $script:Session
        UseBasicParsing = $true
        ErrorAction = "Stop"
        MaximumRedirection = 10
    }
    if ($Body -ne $null) {
        $params["Body"] = $Body
        $params["ContentType"] = "application/x-www-form-urlencoded"
    }
    if (-not [string]::IsNullOrWhiteSpace($OutFile)) {
        $params["OutFile"] = $OutFile
    }

    try {
        return Invoke-WebRequest @params
    }
    catch {
        $response = $_.Exception.Response
        if ($response -and $response.GetResponseStream()) {
            $reader = New-Object System.IO.StreamReader($response.GetResponseStream())
            $bodyText = $reader.ReadToEnd()
            $message = Strip-Html $bodyText
            if ($message.Length -gt 300) {
                $message = $message.Substring(0, 300) + "..."
            }
            throw "请求失败: $Uri`n$message"
        }
        throw
    }
}

function Test-LoggedIn {
    $params = @{
        Uri = "$($script:BaseUrl)/api/v4/user"
        Method = "Get"
        WebSession = $script:Session
        UseBasicParsing = $true
        ErrorAction = "Stop"
        MaximumRedirection = 10
    }

    try {
        $response = Invoke-WebRequest @params
        if ($response.StatusCode -ne 200) {
            return $false
        }
        try {
            $user = $response.Content | ConvertFrom-Json
            return ($null -ne $user.id -or -not [string]::IsNullOrWhiteSpace([string]$user.username))
        }
        catch {
            return ($response.Content -match '"id"\s*:' -and $response.Content -match '"username"\s*:') 
        }
    }
    catch {
        return $false
    }
}

function Login-Ldap {
    param(
        [string]$Username,
        [string]$Password
    )
    $signInUrl = "$($script:BaseUrl)/users/sign_in"
    $page = Invoke-GitLabRequest -Uri $signInUrl
    $formMatch = [regex]::Match(
        $page.Content,
        '(?is)<form\b[^>]*action=["''][^"'']*/users/auth/([^/"'']+)/callback["''][^>]*>(.*?)</form>'
    )
    if (-not $formMatch.Success) {
        throw "未找到 LDAP 登录表单，请确认 GitLab 登录页面结构未变化。"
    }

    $provider = $formMatch.Groups[1].Value
    $payload = Get-RequiredHiddenFields `
        -FormHtml $formMatch.Groups[2].Value `
        -MissingTokenMessage "登录页缺少 authenticity_token，无法自动提交 LDAP 登录。"
    $payload["username"] = $Username
    $payload["password"] = $Password
    $payload["remember_me"] = "0"

    $callbackUrl = "$($script:BaseUrl)/users/auth/$provider/callback"
    $response = Invoke-GitLabRequest -Uri $callbackUrl -Method "Post" -Body $payload
    Assert-LoginSucceeded -ResponseHtml $response.Content -FallbackMessage "LDAP 登录失败，请检查账号密码或网络。"
}

function Login-Standard {
    param(
        [string]$Username,
        [string]$Password
    )
    $signInUrl = "$($script:BaseUrl)/users/sign_in"
    $page = Invoke-GitLabRequest -Uri $signInUrl
    $formMatch = [regex]::Match(
        $page.Content,
        '(?is)<form\b[^>]*action=["''][^"'']*/users/sign_in["''][^>]*>(.*?)</form>'
    )
    if (-not $formMatch.Success) {
        throw "未找到普通登录表单，请确认 GitLab 登录页面结构未变化。"
    }

    $payload = Get-RequiredHiddenFields `
        -FormHtml $formMatch.Groups[1].Value `
        -MissingTokenMessage "普通登录表单缺少 authenticity_token。"
    $payload["user[login]"] = $Username
    $payload["user[password]"] = $Password
    $payload["user[remember_me]"] = "0"

    $response = Invoke-GitLabRequest -Uri $signInUrl -Method "Post" -Body $payload
    Assert-LoginSucceeded -ResponseHtml $response.Content -FallbackMessage "普通登录失败，请检查账号密码或网络。"
}

function Login-GitLab {
    param(
        [string]$Username,
        [string]$Password
    )
    try {
        Login-Ldap -Username $Username -Password $Password
        return "LDAP"
    }
    catch {
        $ldapError = $_.Exception.Message
    }

    try {
        Login-Standard -Username $Username -Password $Password
        return "Standard"
    }
    catch {
        $standardError = $_.Exception.Message
        throw "LDAP 与普通登录都失败。`nLDAP: $ldapError`nStandard: $standardError`n请确认密码是否最新。"
    }
}

function Get-Project {
    param([string]$ProjectPath)
    $encoded = [System.Uri]::EscapeDataString($ProjectPath)
    $url = "$($script:BaseUrl)/api/v4/projects/$encoded"
    $response = Invoke-GitLabRequest -Uri $url
    $data = $response.Content | ConvertFrom-Json
    return [pscustomobject]@{
        Id = [int]$data.id
        PathWithNamespace = [string]$data.path_with_namespace
        WebUrl = [string]$data.web_url
    }
}

function Fetch-AllPages {
    param(
        [string]$Url,
        [string]$Search = ""
    )
    $results = @()
    for ($page = 1; $page -le 10; $page++) {
        $params = @{
            page = $page
            per_page = 100
        }
        if (-not [string]::IsNullOrWhiteSpace($Search)) {
            $params["search"] = $Search
        }
        $query = New-QueryString $params
        $response = Invoke-GitLabRequest -Uri "$Url`?$query"
        $rows = @($response.Content | ConvertFrom-Json)
        if ($rows.Count -eq 0 -or ($rows.Count -eq 1 -and $null -eq $rows[0])) {
            break
        }
        foreach ($row in $rows) {
            $results += $row
        }
        if ($rows.Count -lt 100) {
            break
        }
    }
    return $results
}

function Get-NameScore {
    param(
        [string]$Keyword,
        [string]$Name
    )
    $keywordLower = ($Keyword.Trim()).ToLowerInvariant()
    $nameLower = $Name.ToLowerInvariant()
    if ([string]::IsNullOrWhiteSpace($keywordLower)) {
        return 0.0
    }

    $score = 0.0
    if ($nameLower -eq $keywordLower) {
        $score += 100
    }
    if ($nameLower.StartsWith($keywordLower)) {
        $score += 60
    }
    if ($nameLower.Contains($keywordLower)) {
        $score += 35
    }

    $parts = @($keywordLower -split '[._\-/]+' | Where-Object { $_ })
    if ($parts.Count -gt 0) {
        $matchedParts = @($parts | Where-Object { $nameLower.Contains($_) })
        if ($matchedParts.Count -eq $parts.Count) {
            $score += 15
        }
    }

    $keywordChars = @{}
    foreach ($char in $keywordLower.ToCharArray()) {
        $key = [string]$char
        if (-not $keywordChars.ContainsKey($key)) {
            $keywordChars[$key] = 0
        }
        $keywordChars[$key] += 1
    }
    $common = 0
    foreach ($char in $nameLower.ToCharArray()) {
        $key = [string]$char
        if ($keywordChars.ContainsKey($key) -and $keywordChars[$key] -gt 0) {
            $common += 1
            $keywordChars[$key] -= 1
        }
    }
    $maxLen = [Math]::Max($keywordLower.Length, $nameLower.Length)
    if ($maxLen -gt 0) {
        $score += 30 * ($common / $maxLen)
    }
    return [Math]::Round($score, 3)
}

function Search-Versions {
    param(
        [int]$ProjectId,
        [string]$Keyword
    )
    $tagsUrl = "$($script:BaseUrl)/api/v4/projects/$ProjectId/repository/tags"
    $branchesUrl = "$($script:BaseUrl)/api/v4/projects/$ProjectId/repository/branches"
    $refs = @()

    foreach ($tag in (Fetch-AllPages -Url $tagsUrl -Search $Keyword)) {
        $refs += [pscustomobject]@{
            Type = "tag"
            Name = [string]$tag.name
            Updated = [string]$tag.commit.committed_date
            Score = 0.0
            TypeRank = 1
        }
    }
    foreach ($branch in (Fetch-AllPages -Url $branchesUrl -Search $Keyword)) {
        $refs += [pscustomobject]@{
            Type = "branch"
            Name = [string]$branch.name
            Updated = [string]$branch.commit.committed_date
            Score = 0.0
            TypeRank = 0
        }
    }

    foreach ($ref in $refs) {
        $ref.Score = Get-NameScore -Keyword $Keyword -Name $ref.Name
    }
    return @($refs | Sort-Object @{ Expression = "Score"; Descending = $true }, @{ Expression = "TypeRank"; Descending = $true }, @{ Expression = "Updated"; Descending = $true }, @{ Expression = "Name"; Descending = $true })
}

function Download-Archive {
    param(
        [int]$ProjectId,
        [string]$ArchiveName,
        [string]$RefName
    )
    $downloadRoot = Ensure-DownloadRoot
    $zipName = Get-ArchiveZipName $ArchiveName
    $zipPath = Join-Path $downloadRoot $zipName
    $query = New-QueryString @{ sha = $RefName }
    $url = "$($script:BaseUrl)/api/v4/projects/$ProjectId/repository/archive.zip?$query"
    Invoke-GitLabRequest -Uri $url -OutFile $zipPath | Out-Null
    return $zipPath
}

$form = New-Object System.Windows.Forms.Form
$form.Text = "GitLab 版本下载工具"
$form.Size = New-Object System.Drawing.Size(1080, 780)
$form.MinimumSize = New-Object System.Drawing.Size(980, 680)
$form.StartPosition = "CenterScreen"

$loginGroup = New-Object System.Windows.Forms.GroupBox
$loginGroup.Text = "1) LDAP 登录"
$loginGroup.Location = New-Object System.Drawing.Point(10, 10)
$loginGroup.Size = New-Object System.Drawing.Size(1040, 100)
$loginGroup.Anchor = "Top,Left,Right"
$form.Controls.Add($loginGroup)

$baseLabel = New-Object System.Windows.Forms.Label
$baseLabel.Text = "GitLab 地址:"
$baseLabel.Location = New-Object System.Drawing.Point(12, 28)
$baseLabel.Size = New-Object System.Drawing.Size(75, 22)
$loginGroup.Controls.Add($baseLabel)

$baseBox = New-Object System.Windows.Forms.TextBox
$baseBox.Text = $script:BaseUrl
$baseBox.Location = New-Object System.Drawing.Point(90, 25)
$baseBox.Size = New-Object System.Drawing.Size(300, 24)
$loginGroup.Controls.Add($baseBox)

$userLabel = New-Object System.Windows.Forms.Label
$userLabel.Text = "账号:"
$userLabel.Location = New-Object System.Drawing.Point(405, 28)
$userLabel.Size = New-Object System.Drawing.Size(45, 22)
$loginGroup.Controls.Add($userLabel)

$userBox = New-Object System.Windows.Forms.TextBox
$userBox.Text = $script:DefaultUsername
$userBox.Location = New-Object System.Drawing.Point(450, 25)
$userBox.Size = New-Object System.Drawing.Size(190, 24)
$loginGroup.Controls.Add($userBox)

$passwordLabel = New-Object System.Windows.Forms.Label
$passwordLabel.Text = "密码:"
$passwordLabel.Location = New-Object System.Drawing.Point(655, 28)
$passwordLabel.Size = New-Object System.Drawing.Size(45, 22)
$loginGroup.Controls.Add($passwordLabel)

$passwordBox = New-Object System.Windows.Forms.TextBox
$passwordBox.Text = $script:DefaultPassword
$passwordBox.Location = New-Object System.Drawing.Point(700, 25)
$passwordBox.Size = New-Object System.Drawing.Size(170, 24)
$passwordBox.UseSystemPasswordChar = $true
$loginGroup.Controls.Add($passwordBox)

$ignoreSslBox = New-Object System.Windows.Forms.CheckBox
$ignoreSslBox.Text = "忽略 SSL 证书校验"
$ignoreSslBox.Location = New-Object System.Drawing.Point(90, 60)
$ignoreSslBox.Size = New-Object System.Drawing.Size(180, 24)
$loginGroup.Controls.Add($ignoreSslBox)

$loginButton = New-Object System.Windows.Forms.Button
$loginButton.Text = "登录 LDAP"
$loginButton.Location = New-Object System.Drawing.Point(900, 56)
$loginButton.Size = New-Object System.Drawing.Size(110, 28)
$loginButton.Anchor = "Top,Right"
$loginGroup.Controls.Add($loginButton)

$projectGroup = New-Object System.Windows.Forms.GroupBox
$projectGroup.Text = "2) 选择项目并搜索版本"
$projectGroup.Location = New-Object System.Drawing.Point(10, 120)
$projectGroup.Size = New-Object System.Drawing.Size(1040, 100)
$projectGroup.Anchor = "Top,Left,Right"
$form.Controls.Add($projectGroup)

$projectLabel = New-Object System.Windows.Forms.Label
$projectLabel.Text = "项目:"
$projectLabel.Location = New-Object System.Drawing.Point(12, 30)
$projectLabel.Size = New-Object System.Drawing.Size(45, 22)
$projectGroup.Controls.Add($projectLabel)

$projectCombo = New-Object System.Windows.Forms.ComboBox
$projectCombo.DropDownStyle = "DropDownList"
$projectCombo.Location = New-Object System.Drawing.Point(60, 27)
$projectCombo.Size = New-Object System.Drawing.Size(330, 24)
$projectCombo.Items.AddRange([object[]]$script:ProjectChoices.Keys)
$projectCombo.SelectedIndex = 0
$projectGroup.Controls.Add($projectCombo)

$keywordLabel = New-Object System.Windows.Forms.Label
$keywordLabel.Text = "版本关键字:"
$keywordLabel.Location = New-Object System.Drawing.Point(410, 30)
$keywordLabel.Size = New-Object System.Drawing.Size(85, 22)
$projectGroup.Controls.Add($keywordLabel)

$keywordBox = New-Object System.Windows.Forms.TextBox
$keywordBox.Location = New-Object System.Drawing.Point(500, 27)
$keywordBox.Size = New-Object System.Drawing.Size(260, 24)
$projectGroup.Controls.Add($keywordBox)

$searchButton = New-Object System.Windows.Forms.Button
$searchButton.Text = "搜索版本"
$searchButton.Location = New-Object System.Drawing.Point(900, 25)
$searchButton.Size = New-Object System.Drawing.Size(110, 28)
$searchButton.Anchor = "Top,Right"
$projectGroup.Controls.Add($searchButton)

$tipLabel = New-Object System.Windows.Forms.Label
$tipLabel.Text = "提示: 结果同时包含 tag 和 branch，按相关性排序；双击某一行可直接下载。"
$tipLabel.ForeColor = [System.Drawing.Color]::FromArgb(44, 95, 45)
$tipLabel.Location = New-Object System.Drawing.Point(60, 64)
$tipLabel.Size = New-Object System.Drawing.Size(700, 22)
$projectGroup.Controls.Add($tipLabel)

$resultGroup = New-Object System.Windows.Forms.GroupBox
$resultGroup.Text = "3) 匹配版本（点击选择后下载）"
$resultGroup.Location = New-Object System.Drawing.Point(10, 230)
$resultGroup.Size = New-Object System.Drawing.Size(1040, 330)
$resultGroup.Anchor = "Top,Bottom,Left,Right"
$form.Controls.Add($resultGroup)

$resultList = New-Object System.Windows.Forms.ListView
$resultList.View = "Details"
$resultList.FullRowSelect = $true
$resultList.GridLines = $true
$resultList.HideSelection = $false
$resultList.Location = New-Object System.Drawing.Point(10, 22)
$resultList.Size = New-Object System.Drawing.Size(1020, 298)
$resultList.Anchor = "Top,Bottom,Left,Right"
[void]$resultList.Columns.Add("#", 50)
[void]$resultList.Columns.Add("类型", 90)
[void]$resultList.Columns.Add("版本名", 520)
[void]$resultList.Columns.Add("提交时间", 210)
[void]$resultList.Columns.Add("相关性", 90)
$resultGroup.Controls.Add($resultList)

$downloadButton = New-Object System.Windows.Forms.Button
$downloadButton.Text = "下载选中版本"
$downloadButton.Location = New-Object System.Drawing.Point(10, 570)
$downloadButton.Size = New-Object System.Drawing.Size(120, 30)
$downloadButton.Anchor = "Bottom,Left"
$form.Controls.Add($downloadButton)

$downloadLabel = New-Object System.Windows.Forms.Label
$downloadLabel.Text = "下载位置: $script:DownloadRoot；只下载 zip，不解压"
$downloadLabel.ForeColor = [System.Drawing.Color]::FromArgb(0, 63, 92)
$downloadLabel.Location = New-Object System.Drawing.Point(145, 576)
$downloadLabel.Size = New-Object System.Drawing.Size(850, 22)
$downloadLabel.Anchor = "Bottom,Left,Right"
$form.Controls.Add($downloadLabel)

$logGroup = New-Object System.Windows.Forms.GroupBox
$logGroup.Text = "运行日志"
$logGroup.Location = New-Object System.Drawing.Point(10, 610)
$logGroup.Size = New-Object System.Drawing.Size(1040, 120)
$logGroup.Anchor = "Bottom,Left,Right"
$form.Controls.Add($logGroup)

$logBox = New-Object System.Windows.Forms.TextBox
$logBox.Multiline = $true
$logBox.ScrollBars = "Vertical"
$logBox.ReadOnly = $true
$logBox.Location = New-Object System.Drawing.Point(10, 22)
$logBox.Size = New-Object System.Drawing.Size(1020, 88)
$logBox.Anchor = "Top,Bottom,Left,Right"
$logGroup.Controls.Add($logBox)

function Write-Log {
    param([string]$Message)
    $stamp = Get-Date -Format "HH:mm:ss"
    $logBox.AppendText("[$stamp] $Message`r`n")
}

function Set-Busy {
    param([bool]$Busy)
    $script:Busy = $Busy
    $enabled = -not $Busy
    $loginButton.Enabled = $enabled
    $searchButton.Enabled = $enabled
    $downloadButton.Enabled = $enabled
    if ($Busy) {
        $form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
    }
    else {
        $form.Cursor = [System.Windows.Forms.Cursors]::Default
    }
    [System.Windows.Forms.Application]::DoEvents()
}

function Invoke-UiAction {
    param([scriptblock]$Action)
    if ($script:Busy) {
        return
    }
    try {
        Set-Busy $true
        & $Action
    }
    catch {
        $message = $_.Exception.Message
        Write-Log "发生错误: $message"
        [System.Windows.Forms.MessageBox]::Show($message, "错误", "OK", "Error") | Out-Null
    }
    finally {
        Set-Busy $false
    }
}

function Open-DownloadDirectory {
    param([string]$SelectedPath = "")

    try {
        $downloadRoot = Ensure-DownloadRoot

        if (-not [string]::IsNullOrWhiteSpace($SelectedPath) -and (Test-Path -LiteralPath $SelectedPath)) {
            Start-Process explorer.exe -ArgumentList "/select,`"$SelectedPath`""
            Write-Log "已打开下载目录并高亮文件: $SelectedPath"
            return
        }

        Invoke-Item -LiteralPath $downloadRoot
        Write-Log "已打开下载目录: $downloadRoot"
    }
    catch {
        $message = $_.Exception.Message
        Write-Log "打开下载目录失败: $message"
        [System.Windows.Forms.MessageBox]::Show($message, "错误", "OK", "Error") | Out-Null
    }
}

function Render-Results {
    param([object[]]$Rows)
    $resultList.Items.Clear()
    if ($Rows.Count -eq 0) {
        [System.Windows.Forms.MessageBox]::Show("没有找到匹配版本，请换个关键字试试。", "提示", "OK", "Information") | Out-Null
        return
    }

    for ($i = 0; $i -lt $Rows.Count; $i++) {
        $row = $Rows[$i]
        $updated = "-"
        if (-not [string]::IsNullOrWhiteSpace($row.Updated)) {
            $updated = ($row.Updated -replace 'T', ' ')
            if ($updated.Length -gt 19) {
                $updated = $updated.Substring(0, 19)
            }
        }

        $item = New-Object System.Windows.Forms.ListViewItem(([string]($i + 1)))
        [void]$item.SubItems.Add($row.Type)
        [void]$item.SubItems.Add($row.Name)
        [void]$item.SubItems.Add($updated)
        [void]$item.SubItems.Add(([string]$row.Score))
        $item.Tag = $i
        [void]$resultList.Items.Add($item)
    }
}

function Download-SelectedVersion {
    if ($null -eq $script:Session) {
        [System.Windows.Forms.MessageBox]::Show("请先登录 LDAP。", "提示", "OK", "Warning") | Out-Null
        return
    }
    if ($null -eq $script:CurrentProject -or $script:CurrentResults.Count -eq 0) {
        [System.Windows.Forms.MessageBox]::Show("请先搜索版本并选择一个结果。", "提示", "OK", "Warning") | Out-Null
        return
    }
    if ($resultList.SelectedItems.Count -eq 0) {
        [System.Windows.Forms.MessageBox]::Show("请先在列表中选择一个版本。", "提示", "OK", "Warning") | Out-Null
        return
    }

    Invoke-UiAction {
        $index = [int]$resultList.SelectedItems[0].Tag
        $row = $script:CurrentResults[$index]
        $choice = [string]$projectCombo.SelectedItem
        $prefix = $script:ProjectChoices[$choice].OutputPrefix
        $archiveName = Sanitize-Name "$prefix`_$($row.Name)"
        $zipName = Get-ArchiveZipName $archiveName
        $existing = Get-ExistingDownloads $zipName
        if ($existing.Count -gt 0) {
            $existingText = Format-FileList $existing
            Write-Log "检测到重复下载: $zipName"
            Open-DownloadDirectory -SelectedPath $existing[0].FullName
            [System.Windows.Forms.MessageBox]::Show(
                "检测到该版本已下载过，已打开目录并高亮已存在的文件。`n`n$existingText",
                "重复下载提醒",
                "OK",
                "Warning"
            ) | Out-Null
            return
        }
        Write-Log "开始下载版本: $($row.Name)"
        $zipPath = Download-Archive -ProjectId $script:CurrentProject.Id -ArchiveName $archiveName -RefName $row.Name
        Write-Log "下载完成: $zipPath"
        Open-DownloadDirectory -SelectedPath $zipPath
        [System.Windows.Forms.MessageBox]::Show("版本 $($row.Name) 已下载为 zip。`n`nZIP:`n$zipPath", "下载完成", "OK", "Information") | Out-Null
    }
}

function Start-Login {
    param([bool]$ShowSuccessMessage = $true)

    $username = $userBox.Text.Trim()
    $password = $passwordBox.Text
    $script:BaseUrl = $baseBox.Text.Trim().TrimEnd("/")
    if ([string]::IsNullOrWhiteSpace($username) -or [string]::IsNullOrWhiteSpace($password)) {
        [System.Windows.Forms.MessageBox]::Show("请输入账号和密码。", "提示", "OK", "Warning") | Out-Null
        return
    }
    if ([string]::IsNullOrWhiteSpace($script:BaseUrl)) {
        [System.Windows.Forms.MessageBox]::Show("请输入 GitLab 地址。", "提示", "OK", "Warning") | Out-Null
        return
    }

    Invoke-UiAction {
        Set-SslMode -IgnoreSsl $ignoreSslBox.Checked
        $script:Session = New-Object Microsoft.PowerShell.Commands.WebRequestSession
        Write-Log "开始 LDAP 登录..."
        $mode = Login-GitLab -Username $username -Password $password
        Write-Log "登录成功，模式: $mode"
        if ($ShowSuccessMessage) {
            [System.Windows.Forms.MessageBox]::Show("登录成功（$mode），可以搜索版本了。", "成功", "OK", "Information") | Out-Null
        }
    }
}

$loginButton.Add_Click({ Start-Login -ShowSuccessMessage $true })

$searchButton.Add_Click({
    if ($null -eq $script:Session) {
        [System.Windows.Forms.MessageBox]::Show("请先登录 LDAP。", "提示", "OK", "Warning") | Out-Null
        return
    }
    $choice = [string]$projectCombo.SelectedItem
    $keyword = $keywordBox.Text.Trim()
    if (-not $script:ProjectChoices.Contains($choice)) {
        [System.Windows.Forms.MessageBox]::Show("请选择有效的项目。", "提示", "OK", "Warning") | Out-Null
        return
    }

    Invoke-UiAction {
        Write-Log "开始搜索项目: $choice"
        $project = $null
        $lastError = ""
        foreach ($path in $script:ProjectChoices[$choice].Paths) {
            try {
                $project = Get-Project -ProjectPath $path
                Write-Log "已定位项目: $($project.PathWithNamespace)"
                break
            }
            catch {
                $lastError = $_.Exception.Message
                Write-Log "尝试项目路径失败: $path -> $lastError"
            }
        }
        if ($null -eq $project) {
            throw "无法定位项目，最后错误: $lastError"
        }
        $rows = @(Search-Versions -ProjectId $project.Id -Keyword $keyword)
        $script:CurrentProject = $project
        $script:CurrentResults = $rows
        Write-Log "搜索完成，共匹配 $($rows.Count) 条版本。"
        Render-Results -Rows $rows
    }
})

$downloadButton.Add_Click({ Download-SelectedVersion })
$resultList.Add_DoubleClick({ Download-SelectedVersion })

Write-Log "工具已启动，请先登录 LDAP。"
Write-Log "下载目录: $script:DownloadRoot"
$form.Add_Shown({
    Write-Log "启动后自动登录..."
    Start-Login -ShowSuccessMessage $false
})
[void]$form.ShowDialog()
