$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

# Plants text in a temp file and checks glossary-scan.ps1 flags only GLOSSARY.md _Avoid_ terms.
$scan = Join-Path $PSScriptRoot 'glossary-scan.ps1'
$dir = Join-Path ([IO.Path]::GetTempPath()) "glossary-scan-$PID"
New-Item -ItemType Directory -Force $dir | Out-Null
$utf8 = New-Object System.Text.UTF8Encoding $false

function Test-Scan([string]$text, [bool]$shouldFail) {
    [IO.File]::WriteAllText((Join-Path $dir 'planted.dart'), $text, $utf8)
    $ErrorActionPreference = 'Continue' # scan reports hits on stderr; only the exit code matters here
    & (Get-Process -Id $PID).Path -NoProfile -ExecutionPolicy Bypass -File $scan $dir *> $null
    $failed = $LASTEXITCODE -ne 0
    if ($failed -ne $shouldFail) { throw "glossary-scan on '$text': expected fail=$shouldFail, got fail=$failed" }
}

try {
    foreach ($term in 'venue', 'POI', 'spot', 'trip plan', 'price_mode', 'price level', 'buyer', 'Customer',
        'account', 'Location', 'region', 'city-only', 'Feedback', 'comment', 'Embedding', 'social post',
        'scrape', 'Schedule') {
        Test-Scan "final label = 'a $term here';" $true
    }
    Test-Scan "final label = 'Địa điểm và điểm đến';" $false
    Test-Scan "final label = 'Place and Destination';" $false
    Write-Output 'glossary-scan tests passed'
}
finally {
    Remove-Item -Recurse -Force $dir
}
