# Package the prebuilt Rust libraries from ffi/build-android.ps1. The output
# directory keeps this build separate from earlier qualification artifacts.
param(
    [Parameter(Mandatory)][string]$OutputDirectory
)
$ErrorActionPreference = 'Stop'
$output = [IO.Path]::GetFullPath($OutputDirectory)
Push-Location (Join-Path $PSScriptRoot 'app')
try {
    if (!(Test-Path 'android/key.properties')) { throw 'Release signing configuration is missing.' }
    foreach ($abi in 'arm64-v8a', 'x86_64') {
        if (!(Test-Path "android/app/src/main/jniLibs/$abi/libytm_mobile_ffi.so")) {
            throw "Build the Rust library for $abi first."
        }
    }
    $sdk = if ($env:ANDROID_HOME) { $env:ANDROID_HOME } else { $env:ANDROID_SDK_ROOT }
    if (!$sdk) { throw 'Set ANDROID_HOME or ANDROID_SDK_ROOT.' }
    $signer = Get-ChildItem "$sdk/build-tools/*/apksigner.bat" |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if (!$signer) { throw 'Install Android SDK Build Tools.' }
    $aapt = Join-Path $signer.DirectoryName 'aapt2.exe'
    if ((Get-Content pubspec.yaml -Raw) -notmatch '(?m)^version: ([\d.]+)\+(\d+)\s*$') {
        throw 'Missing version in pubspec.yaml.'
    }
    $identity = "package: name='dev.ytmrs.ytm_mobile' versionCode='$($Matches[2])' versionName='$($Matches[1])'"
    $spotifyDefine = '--dart-define-from-file=spotify.json'
    if ($env:SONELIX_SPOTIFY_CLIENT_ID) {
        $spotifyDefine = "--dart-define=SONELIX_SPOTIFY_CLIENT_ID=$env:SONELIX_SPOTIFY_CLIENT_ID"
    }
    $null = New-Item -ItemType Directory -Force $output
    # Let Flutter regenerate the release registrant after debug integration tests.
    $flags = @('--release', '--target-platform', 'android-arm64,android-x64', '--split-debug-info=build/symbols')
    if ($spotifyDefine) { $flags += $spotifyDefine }
    # Output names follow the published Sonelix release convention. The updater
    # prefers `Sonelix-Android-universal.apk` when a release carries several
    # APK assets, so the universal build must keep that exact name. ABI checks
    # still run on Flutter's original split file names (check_release_abis.py
    # keys its single-ABI expectation on those names).
    $artifacts = foreach ($kind in 'universal', 'split', 'bundle') {
        switch ($kind) {
            universal {
                flutter build apk @flags | Out-Host
                $files = @(@{ Source = 'flutter-apk/app-release.apk'; Name = 'Sonelix-Android-universal.apk' })
            }
            split {
                flutter build apk @flags --split-per-abi | Out-Host
                $files = @(
                    @{ Source = 'flutter-apk/app-arm64-v8a-release.apk'; Name = 'Sonelix-Android-arm64-v8a.apk' },
                    @{ Source = 'flutter-apk/app-x86_64-release.apk'; Name = 'Sonelix-Android-x86_64.apk' }
                )
            }
            bundle {
                flutter build appbundle @flags | Out-Host
                $files = @(@{ Source = 'bundle/release/app-release.aab'; Name = 'Sonelix-Android.aab' })
            }
        }
        if ($LASTEXITCODE) { throw "Flutter $kind build failed ($LASTEXITCODE)." }
        foreach ($file in $files) {
            $source = "build/app/outputs/$($file.Source)"
            & python (Join-Path $PSScriptRoot 'tool/check_release_abis.py') $source
            if ($LASTEXITCODE) { throw "Incomplete or unsupported native ABI: $($file.Source)" }
            if ($file.Source.EndsWith('.apk')) {
                $package = (& $aapt dump badging $source | Select-Object -First 1)
                if (!$package -or !$package.StartsWith($identity)) {
                    throw "Unexpected APK identity or version: $package"
                }
                & $signer.FullName verify $source
                if ($LASTEXITCODE) { throw "Signature verification failed: $($file.Source)" }
                $certs = (& $signer.FullName verify --print-certs $source) -join "`n"
                if ($certs -notmatch 'Signer #1 certificate SHA-256 digest:\s*([0-9a-fA-F]{64})') {
                    throw "Could not read the signing certificate: $($file.Source)"
                }
                $actual = $Matches[1].ToLowerInvariant()
                $expected = (Get-Content 'android/expected-signer.sha256' -Raw).Trim().ToLowerInvariant()
                if (!$expected) { throw 'Missing android/expected-signer.sha256.' }
                if ($actual -ne $expected) {
                    throw "Signer does not match the installed Sonelix identity: $($file.Source)"
                }
            }
            $destination = Join-Path $output $file.Name
            Copy-Item $source $destination -Force
            Get-FileHash $destination
        }
    }
    # The updater and older 1.1.x clients parse one "hash  filename" entry per
    # line. Keep the manifest UTF-8 without a BOM, with two spaces and LF line
    # endings on every platform (Set-Content would add a BOM or CRLF).
    $lines = @($artifacts | ForEach-Object {
        "$($_.Hash.ToLowerInvariant())  $(Split-Path $_.Path -Leaf)"
    })
    $sumsPath = Join-Path $output 'SHA256SUMS.txt'
    $sumsText = ($lines -join "`n") + "`n"
    [System.IO.File]::WriteAllText($sumsPath, $sumsText, [System.Text.UTF8Encoding]::new($false))
    $sumsBytes = [System.IO.File]::ReadAllBytes($sumsPath)
    if ($sumsBytes.Length -ge 3 -and $sumsBytes[0] -eq 0xEF -and $sumsBytes[1] -eq 0xBB -and $sumsBytes[2] -eq 0xBF) {
        throw 'SHA256SUMS.txt must not contain a UTF-8 BOM.'
    }
    if ([System.Text.Encoding]::UTF8.GetString($sumsBytes).Contains("`r")) {
        throw 'SHA256SUMS.txt must use LF line endings.'
    }
} finally {
    Pop-Location
}
