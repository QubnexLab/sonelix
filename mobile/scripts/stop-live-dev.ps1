param()
$ErrorActionPreference='Continue'
try { Invoke-RestMethod -Method Post -Uri http://127.0.0.1:8765/api/stop -TimeoutSec 10 } catch { }
Get-Process scrcpy -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Get-CimInstance Win32_Process -Filter "Name='python.exe'" | Where-Object { $_.CommandLine -match 'dashboard.py' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Write-Host "Sonelix Live Studio stopped."
