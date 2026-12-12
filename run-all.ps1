$ErrorActionPreference = "Stop"
$root = $PSScriptRoot
$apiDir = Join-Path $root "backend\src\YallaMatch.Api"
$dashDir = Join-Path $root "frontend\admin"

Write-Host "Checking local SQL Server connection (Server=.; Database=YallaMatch_MasterDB)..." -ForegroundColor DarkCyan
if (Get-Command sqlcmd -ErrorAction SilentlyContinue) {
    $null = sqlcmd -S . -E -d YallaMatch_MasterDB -Q "SELECT 1" -b 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw "Could not connect to local SQL Server database YallaMatch_MasterDB on Server=.. Ensure MSSQLSERVER service is running."
    }
}

$noRestore = if (Test-Path (Join-Path $apiDir "obj\project.assets.json")) { "--no-restore " } else { "" }
Write-Host "Starting Yalla Match Backend (.NET 10, SQL Server) on http://localhost:5000 ..." -ForegroundColor Green
$apiProc = Start-Process -FilePath "dotnet" `
    -ArgumentList "run ${noRestore}--launch-profile http" `
    -WorkingDirectory $apiDir `
    -NoNewWindow `
    -PassThru

try {
    Write-Host "Waiting for Backend API /health on http://localhost:5000 ..." -ForegroundColor DarkCyan
    $apiReady = $false
    for ($i = 0; $i -lt 60; $i++) {
        if ($apiProc.HasExited) {
            throw "Backend process exited unexpectedly with code $($apiProc.ExitCode)."
        }
        try {
            $resp = Invoke-WebRequest -Uri "http://127.0.0.1:5000/health" -UseBasicParsing -TimeoutSec 2
            if ($resp.StatusCode -eq 200) {
                $apiReady = $true
                break
            }
        } catch { }
        Start-Sleep -Milliseconds 500
    }
    if (-not $apiReady) {
        throw "Backend did not respond on http://localhost:5000/health within 30 seconds."
    }

    Write-Host "Backend ready on SQL Server! Starting Admin Dashboard on http://localhost:5174 ..." -ForegroundColor Cyan
    Write-Host "Login with: admin@yallamatch.local / Admin@12345 (Venue Owner) or superadmin@yallamatch.local / Admin@12345" -ForegroundColor Yellow
    Set-Location $dashDir
    pnpm --filter @workspace/yalla-match run dev
}
finally {
    if ($apiProc -and -not $apiProc.HasExited) {
        Write-Host "Stopping backend process $($apiProc.Id)..." -ForegroundColor DarkGray
        Stop-Process -Id $apiProc.Id -Force -ErrorAction SilentlyContinue
    }
    Get-Process -Name "YallaMatch.Api" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
}
