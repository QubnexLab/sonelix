$ErrorActionPreference = 'Stop'
Push-Location (Join-Path $PSScriptRoot 'app')
try {
    flutter build apk --debug --dart-define-from-file=spotify.json @args
    if ($LASTEXITCODE) { throw "Flutter debug build failed ($LASTEXITCODE)." }
} finally {
    Pop-Location
}
