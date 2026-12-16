param()
$ErrorActionPreference = 'Continue'
$adb = $env:ADB
if (-not $adb) { $adb = 'C:\Users\love\android-sdk\platform-tools\adb.exe' }
if (-not (Test-Path $adb)) { $adb = 'adb' }
Write-Host "== Sonelix device check =="
& $adb version 2>&1 | Select-Object -First 1
$devices = & $adb devices -l 2>&1
$devices | ForEach-Object { Write-Host $_ }
$serial = (& $adb devices 2>&1 | Select-String "`tdevice$" | Select-Object -First 1 | ForEach-Object { ($_ -split "`t")[0] })
if (-not $serial) {
  Write-Host "RESULT: no device/emulator detected. Connect a device (USB debugging) or start an AVD." -ForegroundColor Yellow
  exit 1
}
Write-Host "Serial: $serial"
$props = @{
  model = (& $adb -s $serial shell getprop ro.product.model 2>&1).Trim()
  device = (& $adb -s $serial shell getprop ro.product.device 2>&1).Trim()
  android = (& $adb -s $serial shell getprop ro.build.version.release 2>&1).Trim()
  sdk = (& $adb -s $serial shell getprop ro.build.version.sdk 2>&1).Trim()
  abi = (& $adb -s $serial shell getprop ro.product.cpu.abi 2>&1).Trim()
  abi2 = (& $adb -s $serial shell getprop ro.product.cpu.abi2 2>&1).Trim()
  abis = (& $adb -s $serial shell getprop ro.product.cpu.abilist 2>&1).Trim()
  ram = (& $adb -s $serial shell cat /proc/meminfo 2>&1 | Select-String MemTotal | Select-Object -First 1)
  storage = (& $adb -s $serial shell df -h /data 2>&1 | Select-Object -Last 1)
  density = (& $adb -s $serial shell wm density 2>&1).Trim()
  size = (& $adb -s $serial shell wm size 2>&1).Trim()
}
$props.GetEnumerator() | Sort-Object Name | ForEach-Object { Write-Host ("{0}: {1}" -f $_.Name, $_.Value) }
$abis = $props.abis
$hasArm64 = $abis -match 'arm64-v8a'
$hasArm32 = $abis -match 'armeabi-v7a'
$hasX64 = $abis -match 'x86_64'
Write-Host "== Compatibility =="
Write-Host "arm64-v8a: $hasArm64"
Write-Host "armeabi-v7a: $hasArm32"
Write-Host "x86_64: $hasX64"
if ($hasArm64 -or $hasX64) {
  $mode = if ($hasArm64) { "ARM64" } else { "x86_64 (emulator)" }
  Write-Host "RESULT: device compatible with current Sonelix build ($mode)." -ForegroundColor Green
  exit 0
}
if ($hasArm32) {
  Write-Host "ACTION REQUIRED: device is 32-bit ARM only. Sonelix currently ships arm64-v8a/x86_64 libraries. Add armeabi-v7a Rust/Flutter build support before claiming support." -ForegroundColor Yellow
  exit 3
}
Write-Host "UNSUPPORTED: no supported ABI reported ($abis)." -ForegroundColor Red
exit 2
