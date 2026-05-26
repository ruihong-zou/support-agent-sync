param(
    [string]$Path = ".",

    [int]$MaxDepth = 5,

    [int]$MaxResults = 20
)

$ErrorActionPreference = "Stop"

function Get-Depth {
    param(
        [string]$BasePath,
        [string]$ChildPath
    )

    $base = $BasePath.TrimEnd('\', '/')
    $child = $ChildPath.TrimEnd('\', '/')
    if ($child.Length -le $base.Length) {
        return 0
    }

    $relative = $child.Substring($base.Length).TrimStart('\', '/')
    if ([string]::IsNullOrWhiteSpace($relative)) {
        return 0
    }

    return ($relative -split '[\\/]').Count
}

function Test-IgnoredPath {
    param([string]$FullName)

    $ignoredNames = @(
        '.git',
        '.gradle',
        '.idea',
        '.mvn',
        '.next',
        '.nuxt',
        'node_modules',
        'target',
        'build',
        'dist',
        'out',
        'logs',
        '01_logs',
        '02_database',
        '03_interfaces',
        '03_config_map',
        '04_master_data_rules',
        '05_case',
        '06_exports',
        '99_archive'
    )

    foreach ($name in $ignoredNames) {
        if ($FullName -match "(^|[\\/])$([regex]::Escape($name))([\\/]|$)") {
            return $true
        }
    }

    return $false
}

function Get-CodeScore {
    param([System.IO.DirectoryInfo]$Directory)

    $markerNames = @(
        'pom.xml',
        'build.gradle',
        'settings.gradle',
        'package.json',
        'pnpm-lock.yaml',
        'yarn.lock',
        'tsconfig.json',
        'vite.config.ts',
        'vue.config.js',
        'src'
    )
    $sourceExtensions = @(
        '.java',
        '.kt',
        '.scala',
        '.xml',
        '.properties',
        '.yml',
        '.yaml',
        '.sql',
        '.js',
        '.jsx',
        '.ts',
        '.tsx',
        '.vue',
        '.py'
    )

    $markers = @()
    foreach ($marker in $markerNames) {
        if (Test-Path -LiteralPath (Join-Path $Directory.FullName $marker)) {
            $markers += $marker
        }
    }

    $sourceCount = 0
    Get-ChildItem -LiteralPath $Directory.FullName -Recurse -File -ErrorAction SilentlyContinue |
        Where-Object {
            -not (Test-IgnoredPath -FullName $_.FullName) -and
            $sourceExtensions -contains $_.Extension.ToLowerInvariant()
        } |
        Select-Object -First 200 |
        ForEach-Object { $sourceCount++ }

    $score = ($markers.Count * 20) + [Math]::Min($sourceCount, 50)

    [pscustomobject]@{
        Path        = $Directory.FullName
        Score       = $score
        Markers     = ($markers -join ',')
        SourceFiles = $sourceCount
    }
}

if (-not (Test-Path -LiteralPath $Path)) {
    throw "Path does not exist: $Path"
}

$root = (Resolve-Path -LiteralPath $Path).ProviderPath
$rootItem = Get-Item -LiteralPath $root
if (-not $rootItem.PSIsContainer) {
    $root = Split-Path -Parent $rootItem.FullName
}

$codeDirNames = @('04_code_refs', '07_code_refs', 'code', 'source', 'src', 'project_code', '源码', '项目代码')
$candidateMarkerNames = @(
    'pom.xml',
    'build.gradle',
    'settings.gradle',
    'package.json',
    'pnpm-lock.yaml',
    'yarn.lock',
    'tsconfig.json',
    'vite.config.ts',
    'vue.config.js'
)
$candidateMap = [ordered]@{}
$rootDirectory = Get-Item -LiteralPath $root
$candidateMap[$rootDirectory.FullName] = $rootDirectory

foreach ($name in $codeDirNames) {
    $candidate = Join-Path $root $name
    if (Test-Path -LiteralPath $candidate) {
        $item = Get-Item -LiteralPath $candidate
        if ($item.PSIsContainer -and -not (Test-IgnoredPath -FullName $item.FullName)) {
            $candidateMap[$item.FullName] = $item
        }
    }
}

Get-ChildItem -LiteralPath $root -Recurse -Directory -ErrorAction SilentlyContinue |
    Where-Object {
        (Get-Depth -BasePath $root -ChildPath $_.FullName) -le $MaxDepth -and
        -not (Test-IgnoredPath -FullName $_.FullName)
    } |
    ForEach-Object {
        $hasMarker = $false
        foreach ($marker in $candidateMarkerNames) {
            if (Test-Path -LiteralPath (Join-Path $_.FullName $marker)) {
                $hasMarker = $true
                break
            }
        }

        if ($hasMarker) {
            $candidateMap[$_.FullName] = $_
        }
    }

$results = foreach ($candidate in $candidateMap.Values) {
    Get-CodeScore -Directory $candidate
}

$ranked = @($results | Where-Object { $_.Score -gt 0 } | Sort-Object Score, SourceFiles -Descending | Select-Object -First $MaxResults)

if ($ranked.Count -gt 0) {
    foreach ($entry in $ranked) {
        "CODE_PATH:{0}" -f $entry.Path
        "  score={0}; source_files={1}; markers={2}" -f $entry.Score, $entry.SourceFiles, $entry.Markers
    }
}
else {
    $archives = Get-ChildItem -LiteralPath $root -Recurse -File -Include *.zip,*.7z,*.rar,*.tar,*.gz -ErrorAction SilentlyContinue |
        Where-Object { -not (Test-IgnoredPath -FullName $_.FullName) } |
        Select-Object -First $MaxResults

    if ($archives) {
        foreach ($archive in $archives) {
            "CODE_ARCHIVE:{0}" -f $archive.FullName
        }
        "No extracted project code was found. Extract the code archive before making strict code-level claims."
    }
    else {
        "NO_CODE_PATH: No project code was found under $root."
    }
}
