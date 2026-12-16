param([string]$OutDir)
$ErrorActionPreference='Continue'
$adb = $env:ADB; if(-not $adb){ $adb='C:\Users\love\android-sdk\platform-tools\adb.exe' }
$serial = (& $adb devices 2>&1 | Select-String "`tdevice$" | Select-Object -First 1 | ForEach-Object { ($_ -split "`t")[0] })
if(-not $serial){ Write-Host "No device connected." -ForegroundColor Yellow; exit 1 }
if(-not $OutDir){ $OutDir = Join-Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) 'mobile\screenshots\capture' }
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$name = "sonelix-$(Get-Date -Format 'yyyyMMdd-HHmmss').png"
$dst = Join-Path $OutDir $name
& $adb -s $serial shell screencap -p /sdcard/sonelix_shot.png
& $adb -s $serial pull /sdcard/sonelix_shot.png $dst | Out-Null
if(Test-Path $dst){ Write-Host "Saved: $dst" -ForegroundColor Green } else { Write-Host "Screenshot failed." -ForegroundColor Red; exit 1 }
