# Single source of the GLOSSARY.md _Avoid_ scan, used by tool/smoke.ps1 and CI.
# Vietnamese UI labels (e.g. "địa điểm", "điểm đến") are allowed; only code/docs vocabulary is checked.
param(
    [string[]]$Paths
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$root = Split-Path -Parent $PSScriptRoot
if (-not $Paths) {
    $Paths = 'backend/src', 'backend/tests', 'app/lib', 'app/test' | ForEach-Object { Join-Path $root $_ }
}

$avoided = 'venue', 'poi', 'spot', 'trip plan', 'price_mode', 'price level', 'buyer', 'customer', 'account',
    'location', 'region', 'city-only', 'feedback', 'comment', 'embedding', 'social post', 'scrape', 'schedule'
$pattern = '\b(' + ($avoided -join '|') + ')\b'

$files = Get-ChildItem -Path $Paths -Recurse -File | Select-Object -ExpandProperty FullName
$hits = Select-String -Path $files -Pattern $pattern
if ($hits) {
    $details = ($hits | ForEach-Object { "$($_.Path):$($_.LineNumber): $($_.Line.Trim())" }) -join "`n"
    Write-Error "GLOSSARY.md _Avoid_ term detected:`n$details" -ErrorAction Continue
    exit 1
}
Write-Output 'GLOSSARY.md _Avoid_ scan: clean'
