param(
    [string]$OutputFile = "pashe_achi_backup.dump"
)

$ErrorActionPreference = "Stop"

if (-not $env:DATABASE_URL) {
    throw "DATABASE_URL environment variable is required (postgresql://...)"
}

$pgUrl = $env:DATABASE_URL -replace "^postgresql\+asyncpg://", "postgresql://"

Write-Host "Creating custom-format PostgreSQL backup: $OutputFile"
pg_dump --format=custom --no-owner --no-acl "$pgUrl" -f "$OutputFile"

if ($env:TEST_DATABASE_URL) {
    $testPgUrl = $env:TEST_DATABASE_URL -replace "^postgresql\+asyncpg://", "postgresql://"
    Write-Host "Verifying restore against TEST_DATABASE_URL..."
    pg_restore --no-owner --no-acl -d "$testPgUrl" "$OutputFile"
}
