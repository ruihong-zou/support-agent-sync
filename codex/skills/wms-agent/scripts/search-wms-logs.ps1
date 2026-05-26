param(
    [Parameter(Mandatory = $true)]
    [string]$Path,

    [string[]]$Pattern,

    [string]$StartTime,

    [string]$EndTime,

    [int]$Context = 2,

    [int]$MaxHits = 200,

    [string[]]$Include = @("*.log", "*.txt", "*.csv", "*.out"),

    [switch]$CaseSensitive,

    [switch]$AsRegex
)

$ErrorActionPreference = "Stop"

function Limit-Text {
    param(
        [string]$Text,
        [int]$MaxLength
    )

    if ($null -eq $Text) {
        return ""
    }

    if ($Text.Length -gt $MaxLength) {
        return $Text.Substring(0, $MaxLength) + " ..."
    }

    return $Text
}

function Test-TimeWindow {
    param(
        [string]$Line,
        [Nullable[datetime]]$Start,
        [Nullable[datetime]]$End
    )

    if (-not $Start.HasValue -and -not $End.HasValue) {
        return $true
    }

    $match = [regex]::Match($Line, "\d{4}[-/]\d{2}[-/]\d{2}\s+\d{2}:\d{2}:\d{2}[,.:]\d{3}|\d{4}[-/]\d{2}[-/]\d{2}\s+\d{2}:\d{2}:\d{2}")
    if (-not $match.Success) {
        return $false
    }

    $raw = $match.Value -replace ",", "." -replace ":(\d{3})$", ".$1"
    $formats = @(
        "yyyy-MM-dd HH:mm:ss.fff",
        "yyyy/MM/dd HH:mm:ss.fff",
        "yyyy-MM-dd HH:mm:ss",
        "yyyy/MM/dd HH:mm:ss"
    )

    $lineTime = [datetime]::MinValue
    if (-not [datetime]::TryParseExact($raw, $formats, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$lineTime)) {
        return $false
    }

    if ($Start.HasValue -and $lineTime -lt $Start.Value) {
        return $false
    }
    if ($End.HasValue -and $lineTime -gt $End.Value) {
        return $false
    }
    return $true
}

function Get-SearchFiles {
    param(
        [string]$SearchPath,
        [string[]]$IncludePatterns
    )

    $resolvedPath = (Resolve-Path -LiteralPath $SearchPath).ProviderPath
    $item = Get-Item -LiteralPath $resolvedPath

    if (-not $item.PSIsContainer) {
        return @($item)
    }

    $matchedFiles = foreach ($filter in $IncludePatterns) {
        Get-ChildItem -LiteralPath $item.FullName -Recurse -File -Filter $filter -ErrorAction SilentlyContinue
    }

    return @($matchedFiles | Sort-Object FullName -Unique)
}

if (-not (Test-Path -LiteralPath $Path)) {
    throw "Path does not exist: $Path"
}

$startValue = $null
$endValue = $null

if ($StartTime) {
    $startValue = [datetime]::Parse($StartTime)
}
if ($EndTime) {
    $endValue = [datetime]::Parse($EndTime)
}

if (-not $Pattern -or $Pattern.Count -eq 0) {
    $Pattern = @(
        "RequestLogFilter",
        "TimeoutException",
        "Query_time",
        "Rows_examined",
        "Lock_time",
        "mvc-exception",
        "GeekExceptionResolver",
        "ERROR",
        "WARN",
        "cost=",
        "cost:",
        "No sorting key",
        "MergedFetchPickTask",
        "PutPickTask",
        "StationMsgRcvr",
        "RobotTaskCallbackFacadeImpl",
        "OutOrderUploadServiceImpl",
        "ReceiptStrategyRealizeServiceImpl"
    )
}

$options = [System.Text.RegularExpressions.RegexOptions]::Compiled
if (-not $CaseSensitive) {
    $options = $options -bor [System.Text.RegularExpressions.RegexOptions]::IgnoreCase
}

$matchers = foreach ($rawPattern in $Pattern) {
    $patternText = if ($AsRegex) { $rawPattern } else { [regex]::Escape($rawPattern) }
    [regex]::new($patternText, $options)
}

$files = Get-SearchFiles -SearchPath $Path -IncludePatterns $Include
if ($files.Count -eq 0) {
    "No files matched. Verify the path and Include filters."
    exit 0
}

$hitCount = 0

foreach ($file in $files | Sort-Object FullName) {
    if ($hitCount -ge $MaxHits) {
        break
    }

    $previousLines = [System.Collections.Generic.Queue[object]]::new()
    $afterContextRemaining = 0
    $lineNumber = 0

    foreach ($line in Get-Content -LiteralPath $file.FullName -ReadCount 1) {
        $lineNumber++
        $matched = $false

        if (Test-TimeWindow -Line $line -Start $startValue -End $endValue) {
            foreach ($matcher in $matchers) {
                if ($matcher.IsMatch($line)) {
                    $matched = $true
                    break
                }
            }
        }

        if ($matched) {
            $hitCount++
            "{0}:{1}: {2}" -f $file.FullName, $lineNumber, (Limit-Text -Text $line -MaxLength 800)

            if ($Context -gt 0) {
                foreach ($entry in $previousLines) {
                    "  context {0}: {1}" -f $entry.LineNumber, (Limit-Text -Text $entry.Text -MaxLength 500)
                }
                $afterContextRemaining = [Math]::Max($afterContextRemaining, $Context)
            }

            if ($hitCount -ge $MaxHits) {
                break
            }
        }
        elseif ($afterContextRemaining -gt 0) {
            "  context {0}: {1}" -f $lineNumber, (Limit-Text -Text $line -MaxLength 500)
            $afterContextRemaining--
        }

        if ($Context -gt 0) {
            $previousLines.Enqueue([pscustomobject]@{
                LineNumber = $lineNumber
                Text       = $line
            })

            while ($previousLines.Count -gt $Context) {
                [void]$previousLines.Dequeue()
            }
        }
    }
}

if ($hitCount -eq 0) {
    "No hits. Verify the time window, timezone, file coverage, object ids, and patterns."
}
else {
    "Total hits: $hitCount"
}
