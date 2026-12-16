param()
$ErrorActionPreference='Continue'
try { Invoke-RestMethod -Method Post -Uri http://127.0.0.1:8765/api/hot-restart -TimeoutSec 10 } catch { Write-Host "Dashboard not reachable: $_" -ForegroundColor Yellow }
