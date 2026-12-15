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
    $null = New-Item -ItemType Directory -Force $output
    # Let Flutter regenerate the release registrant after debug integration tests.
    $flags = @('--release', '--target-platform', 'android-arm64,android-x64', '--split-debug-info=build/symbols')
    $artifacts = foreach ($kind in 'universal', 'split', 'bundle') {
        switch ($kind) {
            universal {
                flutter build apk @flags | Out-Host
                $files = @('flutter-apk/app-release.apk')
            }
            split {
                flutter build apk @flags --split-per-abi | Out-Host
                $files = @('flutter-apk/app-arm64-v8a-release.apk', 'flutter-apk/app-x86_64-release.apk')
            }
            bundle {
                flutter build appbundle @flags | Out-Host
                $files = @('bundle/release/app-release.aab')
            }
        }
        if ($LASTEXITCODE) { throw "Flutter $kind build failed ($LASTEXITCODE)." }
        foreach ($file in $files) {
            $source = "build/app/outputs/$file"
            & python (Join-Path $PSScriptRoot 'tool/check_release_abis.py') $source
            if ($LASTEXITCODE) { throw "Incomplete or unsupported native ABI: $file" }
            if ($file.EndsWith('.apk')) {
                & $signer.FullName verify $source
                if ($LASTEXITCODE) { throw "Signature verification failed: $file" }
                $certs = (& $signer.FullName verify --print-certs $source) -join "`n"
                if ($certs -notmatch 'Signer #1 certificate SHA-256 digest:\s*([0-9a-fA-F]{64})') {
                    throw "Could not read the signing certificate: $file"
                }
                $actual = $Matches[1].ToLowerInvariant()
                $expected = (Get-Content 'android/expected-signer.sha256' -Raw).Trim().ToLowerInvariant()
                if (!$expected) { throw 'Missing android/expected-signer.sha256.' }
                if ($actual -ne $expected) {
                    throw "Signer does not match the installed Sonelix identity: $file"
                }
            }
            Copy-Item $source $output -Force
            Get-FileHash (Join-Path $output (Split-Path $source -Leaf))
        }
    }
    $artifacts | ForEach-Object {
        "$($_.Hash.ToLowerInvariant())  $($_.Path)"
    } | Set-Content (Join-Path $output 'SHA256SUMS.txt') -Encoding ascii
} finally {
    Pop-Location
}
