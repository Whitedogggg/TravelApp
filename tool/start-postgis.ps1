$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$name = 'travelapp-postgis'

$existing = docker ps -a --filter "name=^$name$" --format '{{.Names}}'
if ($LASTEXITCODE -ne 0) { throw 'docker ps failed' }

if ([string]::IsNullOrWhiteSpace($existing)) {
    docker run -d --name $name `
        -e POSTGRES_USER=postgres `
        -e POSTGRES_DB=travelapp `
        -e POSTGRES_HOST_AUTH_METHOD=trust `
        -p 127.0.0.1:5433:5432 `
        -v travelapp-postgis-data:/var/lib/postgresql `
        postgis/postgis
    if ($LASTEXITCODE -ne 0) { throw 'docker run postgis/postgis failed' }
} else {
    docker start $name *> $null
    if ($LASTEXITCODE -ne 0) { throw 'docker start travelapp-postgis failed' }
}

$deadline = (Get-Date).AddMinutes(3)
do {
    Start-Sleep -Seconds 3
    docker exec $name pg_isready *> $null
    $ok = ($LASTEXITCODE -eq 0)
} while (-not $ok -and (Get-Date) -lt $deadline)

if (-not $ok) {
    docker logs $name
    throw 'PostgreSQL + PostGIS did not become ready'
}

docker exec $name psql -U postgres -d travelapp -c 'CREATE EXTENSION IF NOT EXISTS postgis; SELECT PostGIS_Version();'
if ($LASTEXITCODE -ne 0) { throw 'CREATE EXTENSION postgis failed' }
