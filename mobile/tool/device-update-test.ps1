# Physical-device updater test (Android)
#
# Installs the current signed release in place, then walks the operator through
# the in-app update to the newer test build. This script never wipes data and
# never uses `adb install` for the update under test: the updater must perform
# the download and open Android's confirmation dialog itself.
param(
    [Parameter(Mandatory = $true)][string]$CurrentApk,
    [Parameter(Mandatory = $true)][string]$Serial = ''
)

$ErrorActionPreference = 'Stop'
$adb = Join-Path $env:ANDROID_HOME 'platform-tools/adb.exe'
if (!(Test-Path $adb)) { throw 'Set ANDROID_HOME to the Android SDK.' }

function Adb {
    if ($Serial) { & $adb -s $Serial @args } else { & $adb @args }
}

$devices = (& $adb devices) | Select-String 'device$' | ForEach-Object { ($_ -split '\s+')[0] }
if ($devices.Count -eq 0) {
    Write-Error 'No Android device is connected. Enable USB debugging and accept the RSA prompt.'
    exit 2
}
if (!$Serial) { $Serial = $devices[0] }
Write-Host "Using device: $Serial"

Write-Host 'Installing the current signed build in place (data preserved)...'
Adb install -r $CurrentApk
if ($LASTEXITCODE) { throw 'In-place install failed.' }

$before = Adb shell dumpsys package dev.ytmrs.ytm_mobile |
    Select-String 'versionCode=|versionName=' | Select-Object -First 2
Write-Host ($before -join "`n")

Write-Host ''
Write-Host 'On the device:' -ForegroundColor Cyan
Write-Host '  1. Open Sonelix > Settings > About Sonelix.'
Write-Host '  2. Enable "Update channel" pre-release (the test build is a pre-release).'
Write-Host '  3. Tap "Check for updates" and confirm 1.1.6 (or newer) appears.'
Write-Host '  4. Tap "Download and install"; watch progress and verify the SHA-256/signer step.'
Write-Host '  5. Confirm Android's installer dialog. Do NOT uninstall the app.'
Write-Host '  6. After the update, verify versionCode increased and that history, favorites,'
Write-Host '     playlists and settings are still present.'
Write-Host ''
Write-Host 'Then re-run this command to capture the resulting package state:'
Write-Host "  `$adb -s $Serial shell dumpsys package dev.ytmrs.ytm_mobile | Select-String 'versionCode=|versionName=|codePath'"
