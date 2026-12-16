param([string]$Avd='ytm-test')
$ErrorActionPreference='Continue'
$emu = $env:EMULATOR; if(-not $emu){ $emu='C:\Users\love\android-sdk\emulator\emulator.exe' }
$adb = $env:ADB; if(-not $adb){ $adb='C:\Users\love\android-sdk\platform-tools\adb.exe' }
# already running?
$devices = & $adb devices 2>&1 | Out-String
if($devices -match 'emulator-\d+\s+device'){
  Write-Host "Emulator already running." -ForegroundColor Green
  exit 0
}
if(-not (Test-Path $emu)){ Write-Host "Emulator not found: $emu" -ForegroundColor Red; exit 1 }
Write-Host "Starting emulator $Avd (low-RAM profile)..."
# Lightweight flags: no boot anim, no snapshot save on exit is NOT forced (preserve quick boot), 2 cores, host GPU.
$args = @('-avd',$Avd,'-no-boot-anim','-netdelay','none','-netspeed','full','-gpu','auto','-accel','on')
Start-Process -FilePath $emu -ArgumentList $args -WindowStyle Normal
Write-Host "Waiting for device..."
& $adb wait-for-device
# wait for boot
$boot=''; for($i=0;$i -lt 180;$i++){ $boot = (& $adb shell getprop sys.boot_completed 2>&1 | Out-String).Trim(); if($boot -match '1'){ break }; Start-Sleep -Seconds 2 }
if($boot -match '1'){ Write-Host "Emulator booted." -ForegroundColor Green; exit 0 }
Write-Host "Emulator did not report boot completion in time." -ForegroundColor Yellow; exit 2
