<#
.SYNOPSIS
  Starts the Pashe Achi backend with a public HTTPS URL for phones and browsers.

.DESCRIPTION
  1. Builds the Flutter web app and admin dashboard if they are missing (or with -Rebuild).
  2. Opens a free Cloudflare quick tunnel to http://localhost:8000.
  3. Starts the FastAPI server, which serves:
       /           Flutter web app
       /admin/     admin dashboard (admin accounts only)
       /share/...  public live-location SOS pages
       /api/v1     REST API, /ws WebSocket
  4. Announces the tunnel URL on ntfy.sh so installed Android apps find the
     server automatically (no rebuild needed when the URL changes).

  Press Ctrl+C to stop everything.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File backend\scripts\start_demo.ps1
  powershell -ExecutionPolicy Bypass -File backend\scripts\start_demo.ps1 -Rebuild
  powershell -ExecutionPolicy Bypass -File backend\scripts\start_demo.ps1 -LocalOnly
#>
param(
    [switch]$Rebuild,
    [switch]$LocalOnly,
    [int]$Port = 8080
)

$ErrorActionPreference = 'Stop'
$backendDir = Split-Path -Parent $PSScriptRoot
$rootDir = Split-Path -Parent $backendDir
$python = Join-Path $backendDir '.venv\Scripts\python.exe'
if (-not (Test-Path $python)) { $python = 'python' }

function Write-Step($text) { Write-Host "`n==> $text" -ForegroundColor Cyan }

# Free the port if an old server is still running.
Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue |
    ForEach-Object { Stop-Process -Id $_.OwningProcess -Force -ErrorAction SilentlyContinue }

$webIndex = Join-Path $rootDir 'build\web\index.html'
$webStale = -not (Test-Path $webIndex)
if (-not $webStale) {
    $webTime = (Get-Item $webIndex).LastWriteTime
    $newerDart = Get-ChildItem (Join-Path $rootDir 'lib'), (Join-Path $rootDir 'web') -Recurse -File -ErrorAction SilentlyContinue |
        Where-Object { $_.LastWriteTime -gt $webTime } | Select-Object -First 1
    if ($newerDart) { $webStale = $true }
}
if ($Rebuild -or $webStale) {
    Write-Step 'Building Flutter web app (takes ~1 minute)'
    Push-Location $rootDir
    try {
        flutter build web --release --no-tree-shake-icons
        if ($LASTEXITCODE -ne 0) { throw "flutter build web failed with exit code $LASTEXITCODE" }
    } finally { Pop-Location }
}

$adminDir = Join-Path $rootDir 'admin_dashboard'
$adminIndex = Join-Path $adminDir 'dist\index.html'
$adminStale = -not (Test-Path $adminIndex)
if (-not $adminStale) {
    $adminTime = (Get-Item $adminIndex).LastWriteTime
    $newerAdmin = Get-ChildItem (Join-Path $adminDir 'src') -Recurse -File -ErrorAction SilentlyContinue |
        Where-Object { $_.LastWriteTime -gt $adminTime } | Select-Object -First 1
    if ($newerAdmin) { $adminStale = $true }
}
if ($Rebuild -or $adminStale) {
    Write-Step 'Building admin dashboard'
    Push-Location $adminDir
    try {
        if (-not (Test-Path 'node_modules')) { npm install; if ($LASTEXITCODE -ne 0) { throw 'npm install failed' } }
        npm run build
        if ($LASTEXITCODE -ne 0) { throw 'admin_dashboard build failed' }
    } finally { Pop-Location }
}

$tunnel = $null
$publicUrl = ''
if (-not $LocalOnly) {
    $cloudflared = (Get-Command cloudflared -ErrorAction SilentlyContinue).Source
    if (-not $cloudflared -and (Test-Path 'C:\Program Files (x86)\cloudflared\cloudflared.exe')) {
        $cloudflared = 'C:\Program Files (x86)\cloudflared\cloudflared.exe'
    }
    if (-not $cloudflared) {
        Write-Warning 'cloudflared not found - running local only. Install: winget install Cloudflare.cloudflared'
    } else {
        Write-Step 'Opening Cloudflare quick tunnel'
        $log = Join-Path $env:TEMP 'pashe_achi_tunnel.log'
        Remove-Item $log -ErrorAction SilentlyContinue
        $tunnel = Start-Process -FilePath $cloudflared `
            -ArgumentList @('tunnel', '--no-autoupdate', '--url', "http://localhost:$Port") `
            -RedirectStandardError $log -RedirectStandardOutput "$log.out" `
            -WindowStyle Hidden -PassThru
        for ($i = 0; $i -lt 60 -and -not $publicUrl; $i++) {
            Start-Sleep -Milliseconds 500
            if (Test-Path $log) {
                $m = Select-String -Path $log -Pattern 'https://[a-z0-9-]+\.trycloudflare\.com' | Select-Object -First 1
                if ($m) { $publicUrl = $m.Matches[0].Value }
            }
        }
        if (-not $publicUrl) { Write-Warning "Tunnel URL not detected yet; see $log" }
    }
}

$lan = (Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
    Where-Object { $_.IPAddress -notmatch '^(127\.|169\.254\.)' -and $_.PrefixOrigin -ne 'WellKnown' } |
    Select-Object -First 1).IPAddress

Write-Host ''
Write-Host '================ Pashe Achi is starting ================' -ForegroundColor Green
if ($publicUrl) {
    Write-Host "  Public web app : $publicUrl/"            -ForegroundColor Yellow
    Write-Host "  Admin dashboard: $publicUrl/admin/"
    Write-Host "  API            : $publicUrl/api/v1"
    Write-Host '  Android app    : finds this server automatically (or paste the URL in the login screen server chip)'
}
Write-Host "  Local web app  : http://localhost:$Port/"
if ($lan) { Write-Host "  Same Wi-Fi     : http://${lan}:$Port/" }
Write-Host "  API docs       : http://localhost:$Port/docs"
Write-Host '  Stop           : Ctrl+C'
Write-Host '========================================================' -ForegroundColor Green

$env:PUBLIC_URL = $publicUrl
# Passed via env because uvicorn's CLI expands a literal * as a file glob on Windows.
$env:FORWARDED_ALLOW_IPS = '*'
Push-Location $backendDir
try {
    Write-Step 'Applying database migrations (Supabase)'
    & $python -m alembic upgrade head
    Write-Step "Starting FastAPI server on port $Port"
    & $python -m uvicorn app.main:app --host 0.0.0.0 --port $Port --proxy-headers
} finally {
    Pop-Location
    if ($tunnel -and -not $tunnel.HasExited) { Stop-Process -Id $tunnel.Id -Force -ErrorAction SilentlyContinue }
}
