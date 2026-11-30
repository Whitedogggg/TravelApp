$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$root = Split-Path -Parent $PSScriptRoot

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
    flutter build apk --debug
    if ($LASTEXITCODE -ne 0) { throw 'flutter build apk failed' }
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
