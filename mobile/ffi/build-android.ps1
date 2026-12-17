# Build the Rust FFI library for Android and install it into the app's jniLibs.
#
# The NDK's clang driver is the linker: it understands every flag rustc passes
# (-Wl,--version-script, -z ..., --eh-frame-hdr), unlike calling ld.lld directly.
#
# Usage (from mobile/ffi):
#   .\build-android.ps1                 # release, arm64-v8a + x86_64
#   .\build-android.ps1 -Abi arm64-v8a  # one ABI only
#   .\build-android.ps1 -Debug          # debug build
#
# Requires: rustup targets aarch64-linux-android / x86_64-linux-android and an
# Android NDK (set ANDROID_NDK_HOME, or edit $Ndk below).

param(
    [ValidateSet('arm64-v8a', 'x86_64', 'all')]
    [string]$Abi = 'all',
    [switch]$Debug
)

$ErrorActionPreference = 'Stop'

$Ndk = if ($env:ANDROID_NDK_HOME) { $env:ANDROID_NDK_HOME }
       elseif ($env:ANDROID_NDK_ROOT) { $env:ANDROID_NDK_ROOT }
       else {
           $sdk = @($env:ANDROID_HOME, $env:ANDROID_SDK_ROOT, "$env:LOCALAPPDATA\Android\Sdk", "$HOME\android-sdk") |
               Where-Object { $_ -and (Test-Path (Join-Path $_ 'ndk\29.0.14206865')) } |
               Select-Object -First 1
           if (-not $sdk) { throw 'Install NDK 29.0.14206865 or set ANDROID_NDK_HOME.' }
           Join-Path $sdk 'ndk\29.0.14206865'
       }
$Api = 24
$Prebuilt = Join-Path $Ndk 'toolchains\llvm\prebuilt\windows-x86_64'
$Bin = Join-Path $Prebuilt 'bin'
$Sysroot = Join-Path $Prebuilt 'sysroot'

if (-not (Test-Path $Bin)) { throw "NDK toolchain not found at $Bin. Set ANDROID_NDK_HOME." }

# bindgen (rquickjs) needs libclang and the target sysroot.
if (-not $env:LIBCLANG_PATH) { $env:LIBCLANG_PATH = $Bin }
$resourceDir = (& "$Bin\clang.exe" -print-resource-dir) -replace '\\', '/'
$env:PATH = "$Bin;$env:PATH"
if (-not $env:CARGO_BUILD_JOBS) { $env:CARGO_BUILD_JOBS = '2' }

$Targets = switch ($Abi) {
    'arm64-v8a' { @(@{ Triple = 'aarch64-linux-android'; Clang = 'aarch64-linux-android'; Out = 'arm64-v8a' }) }
    'x86_64'    { @(@{ Triple = 'x86_64-linux-android';  Clang = 'x86_64-linux-android';  Out = 'x86_64' }) }
    default     { @(
        @{ Triple = 'aarch64-linux-android'; Clang = 'aarch64-linux-android'; Out = 'arm64-v8a' },
        @{ Triple = 'x86_64-linux-android';  Clang = 'x86_64-linux-android';  Out = 'x86_64' }
    ) }
}

$Profile = if ($Debug) { 'debug' } else { 'release' }
$JniLibs = Resolve-Path (Join-Path $PSScriptRoot '..\app\android\app\src\main') |
    ForEach-Object { Join-Path $_ 'jniLibs' }

foreach ($t in $Targets) {
    $triple = $t.Triple
    $underscored = $triple -replace '-', '_'
    $upper = $triple.ToUpper() -replace '-', '_'
    $clang = Join-Path $Bin "$($t.Clang)$Api-clang.cmd"

    # Linker for rustc, compiler/archiver for cc-rs, sysroot for bindgen.
    Set-Item -Path "Env:CARGO_TARGET_${upper}_LINKER" -Value $clang
    Set-Item -Path "Env:CC_$underscored" -Value $clang
    Set-Item -Path "Env:CXX_$underscored" -Value (Join-Path $Bin "$($t.Clang)$Api-clang++.cmd")
    Set-Item -Path "Env:AR_$underscored" -Value (Join-Path $Bin 'llvm-ar.exe')
    Set-Item -Path "Env:CFLAGS_$underscored" -Value "--sysroot=$Sysroot"
    # bindgen parses these like a shell: backslashes would be eaten, so use
    # forward slashes in every path passed to clang here.
    $sysrootClang = $Sysroot -replace '\\', '/'
    Set-Item -Path "Env:BINDGEN_EXTRA_CLANG_ARGS_$underscored" -Value "--target=$($t.Clang)$Api --sysroot=`"$sysrootClang`" -resource-dir=`"$resourceDir`""

    Write-Host "==> Building $triple ($Profile)"
    $args = @('build', '--locked', '--manifest-path', "$PSScriptRoot\Cargo.toml", '--target', $triple)
    if (-not $Debug) { $args += '--release' }
    & cargo @args
    if ($LASTEXITCODE -ne 0) { throw "cargo build failed for $triple" }

    $so = Join-Path $PSScriptRoot "target\$triple\$Profile\libytm_mobile_ffi.so"
    $dest = Join-Path $JniLibs $t.Out
    New-Item -ItemType Directory -Force -Path $dest | Out-Null
    Copy-Item $so $dest -Force
    Write-Host "==> Installed $so -> $dest"
}

Write-Host 'Done. Rebuild the Flutter APK to package the new libraries.'
