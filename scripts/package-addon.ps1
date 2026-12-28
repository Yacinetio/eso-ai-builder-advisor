# Builds an addon zip for ESOUI / Minion: release\<Addon>-<version>.zip
# Usage: powershell -File scripts\package-addon.ps1 [-Addon AIBuildAdvisor|SessionLoot]
# Developer-only files (tests, Install.bat) are left out of the zip.
param([string]$Addon = "AIBuildAdvisor")
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$root = Split-Path -Parent $PSScriptRoot
$source = Join-Path $root "addon\$Addon"
$manifestPath = Join-Path $source "$Addon.txt"
if (-not (Test-Path $manifestPath)) { throw "No manifest $manifestPath" }
$manifest = Get-Content $manifestPath
$version = ($manifest | Where-Object { $_ -match '^## Version:' } | Select-Object -First 1) -replace '^## Version:\s*', ''
if (-not $version) { throw "No '## Version:' line in the manifest." }

$outDir = Join-Path $root "release"
New-Item -ItemType Directory -Force $outDir | Out-Null
$zipPath = Join-Path $outDir "$Addon-$version.zip"
if (Test-Path $zipPath) { Remove-Item $zipPath }

# Entry names use "/" and start with the addon folder, as ESO and Minion expect.
$zip = [System.IO.Compression.ZipFile]::Open($zipPath, "Create")
try {
    Get-ChildItem $source -Recurse -File | Where-Object {
        $relative = $_.FullName.Substring($source.Length).TrimStart("\")
        -not ($relative -like "tests\*" -or $relative -eq "Install.bat")
    } | ForEach-Object {
        $relative = $_.FullName.Substring($source.Length).TrimStart("\").Replace("\", "/")
        [void][System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $_.FullName, "$Addon/$relative", "Optimal")
    }
} finally {
    $zip.Dispose()
}
Write-Host "Created $zipPath"
