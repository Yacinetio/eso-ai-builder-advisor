# Builds the addon zip for ESOUI / Minion: release\AIBuildAdvisor-<version>.zip
# Usage: powershell -File scripts\package-addon.ps1
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$root = Split-Path -Parent $PSScriptRoot
$addon = Join-Path $root "addon\AIBuildAdvisor"
$manifest = Get-Content (Join-Path $addon "AIBuildAdvisor.txt")
$version = ($manifest | Where-Object { $_ -match '^## Version:' } | Select-Object -First 1) -replace '^## Version:\s*', ''
if (-not $version) { throw "No '## Version:' line in the manifest." }

$outDir = Join-Path $root "release"
New-Item -ItemType Directory -Force $outDir | Out-Null
$zipPath = Join-Path $outDir "AIBuildAdvisor-$version.zip"
if (Test-Path $zipPath) { Remove-Item $zipPath }

# Entry names use "/" and start with the addon folder, as ESO and Minion expect.
$zip = [System.IO.Compression.ZipFile]::Open($zipPath, "Create")
try {
    Get-ChildItem $addon -Recurse -File | ForEach-Object {
        $relative = $_.FullName.Substring($addon.Length).TrimStart("\").Replace("\", "/")
        [void][System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $_.FullName, "AIBuildAdvisor/$relative", "Optimal")
    }
} finally {
    $zip.Dispose()
}
Write-Host "Created $zipPath"
