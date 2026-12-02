param(
    [switch]$Fast
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$root = Split-Path -Parent $PSScriptRoot

# Deterministic guardrails: LF line endings for SQLx migrations & GLOSSARY.md _Avoid_ scan.
$crlfMigrations = Get-ChildItem (Join-Path $root 'backend\migrations') -Filter '*.sql' |
    Where-Object { [IO.File]::ReadAllText($_.FullName).Contains("`r") }
if ($crlfMigrations) {
    $names = ($crlfMigrations | ForEach-Object { $_.Name }) -join ', '
    throw "SQL migrations must use LF line endings (found CRLF in: $names)"
}

& (Join-Path $root 'tool\glossary-scan.tests.ps1')
& (Join-Path $root 'tool\glossary-scan.ps1')
if ($LASTEXITCODE -ne 0) { throw 'GLOSSARY.md _Avoid_ scan failed' }

& (Join-Path $root 'tool\start-postgis.ps1')

$postgis = docker exec travelapp-postgis psql -U postgres -d travelapp -tAc 'SELECT PostGIS_Version();'
if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($postgis)) {
    throw 'PostgreSQL + PostGIS smoke check failed'
}
Write-Output "PostGIS smoke check: $postgis"

Push-Location (Join-Path $root 'app')
try {
    flutter analyze
    if ($LASTEXITCODE -ne 0) { throw 'flutter analyze failed' }
    flutter test
    if ($LASTEXITCODE -ne 0) { throw 'flutter test failed' }
    if (-not $Fast) {
        flutter build apk --debug
        if ($LASTEXITCODE -ne 0) { throw 'flutter build apk failed' }
    }
}
finally {
    Pop-Location
}

Push-Location (Join-Path $root 'backend')
try {
    cargo fmt --check
    if ($LASTEXITCODE -ne 0) { throw 'cargo fmt --check failed' }
    cargo clippy --all-targets -- -D warnings
    if ($LASTEXITCODE -ne 0) { throw 'cargo clippy failed' }
    cargo test
    if ($LASTEXITCODE -ne 0) { throw 'cargo test failed' }
    cargo run --quiet -- --smoke-check
    if ($LASTEXITCODE -ne 0) { throw 'cargo run failed' }
}
finally {
    Pop-Location
}
