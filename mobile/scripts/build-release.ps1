param([Parameter(Mandatory)][string]$OutputDirectory)
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
& (Join-Path $root 'mobile\build-release.ps1') -OutputDirectory $OutputDirectory
