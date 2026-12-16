param([switch]$NoScrcpy)
$ErrorActionPreference='Continue'
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$adb = $env:ADB; if(-not $adb){ $adb='C:\Users\love\android-sdk\platform-tools\adb.exe' }
$env:ADB = $adb
$env:FLUTTER = $env:FLUTTER; if(-not $env:FLUTTER){ $env:FLUTTER='C:\Users\love\devtools\flutter-sdk\flutter\bin\flutter.bat' }
Write-Host "== Sonelix Live Studio (emulator mode) =="

# Ensure emulator/device
$serial = (& $adb devices 2>&1 | Select-String "`tdevice$" | Select-Object -First 1 | ForEach-Object { ($_ -split "`t")[0] })
if(-not $serial){
  Write-Host "No device/emulator detected. Starting ytm-test AVD..."
  & "$PSScriptRoot\start-emulator.ps1" -Avd ytm-test
  $serial = (& $adb devices 2>&1 | Select-String "`tdevice$" | Select-Object -First 1 | ForEach-Object { ($_ -split "`t")[0] })
}
if(-not $serial){ Write-Host "No device available. Aborting." -ForegroundColor Red; exit 1 }
Write-Host "Device: $serial"
& "$PSScriptRoot\device-check.ps1"

# scrcpy (interactive live screen)
if(-not $NoScrcpy){
  $scrcpyCmd = $null
  $cmd = Get-Command scrcpy -ErrorAction SilentlyContinue
  if($cmd){ $scrcpyCmd = $cmd.Source }
  $wingetScrcpy = Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages" -Recurse -Filter scrcpy.exe -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName
  foreach($c in @($wingetScrcpy,'C:\Users\love\devtools\scrcpy\scrcpy.exe','C:\scrcpy\scrcpy.exe')){ if($c -and (Test-Path $c) -and -not $scrcpyCmd){ $scrcpyCmd=$c } }
  if($scrcpyCmd){
    Write-Host "Starting scrcpy (low FPS for 8GB RAM)..."
    Start-Process -FilePath $scrcpyCmd -ArgumentList @('-s',$serial,'--max-size','960','--max-fps','20','--video-bit-rate','2M','--window-title','Sonelix Dev (Emulator)','--stay-awake') -WindowStyle Normal
  } else {
    Write-Host "scrcpy not found. Install official scrcpy (winget install Genymobile.scrcpy) for interactive live screen." -ForegroundColor Yellow
  }
}

# dashboard
$py = (Get-Command python -ErrorAction SilentlyContinue | Select-Object -First 1).Source
if(-not $py){ $py='python' }
Write-Host "Starting dashboard at http://127.0.0.1:8765 ..."
Start-Process -FilePath $py -ArgumentList @("$PSScriptRoot\dashboard.py") -WorkingDirectory $root -WindowStyle Minimized
Start-Sleep -Seconds 1
Start-Process "http://127.0.0.1:8765"
Write-Host "Dashboard ready. Use Launch / Attach for flutter run, then Hot Reload after Dart edits." -ForegroundColor Green
