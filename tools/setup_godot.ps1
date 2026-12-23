# Installs the pinned Godot editor and the Windows export template. Files are verified before use.
# -CacheDir: folder checked for already downloaded archives, and where downloads are stored.
param([string]$CacheDir = (Join-Path ([IO.Path]::GetTempPath()) 'godot-download'))
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\common.ps1"
Add-Type -AssemblyName System.IO.Compression.FileSystem

$version = $GodotInfo.version
$base = "https://github.com/godotengine/godot/releases/download/$version-stable"
$editorDir = "C:\tools\godot\$version"
$templateDir = "$env:APPDATA\Godot\export_templates\$version.stable"

function Get-Verified([string]$Name, [string]$Expected) {
    New-Item -ItemType Directory -Force $CacheDir | Out-Null
    $path = Join-Path $CacheDir $Name
    if (-not (Test-Path $path)) {
        curl.exe -fsSL --retry 3 -o $path "$base/$Name"
        if ($LASTEXITCODE -ne 0) { throw "Download failed: $Name" }
    }
    $actual = (Get-FileHash $path -Algorithm SHA512).Hash.ToLower()
    if ($actual -ne $Expected) { throw "SHA-512 mismatch: $Name`n  expected $Expected`n  actual   $actual" }
    return $path
}

function Expand-Entries([string]$Archive, [string[]]$Names, [string]$Destination) {
    New-Item -ItemType Directory -Force $Destination | Out-Null
    $zip = [IO.Compression.ZipFile]::OpenRead($Archive)
    try {
        foreach ($name in $Names) {
            $entry = $zip.GetEntry($name)
            if (-not $entry) { throw "$name is not in $Archive" }
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, (Join-Path $Destination $entry.Name), $true)
        }
    } finally { $zip.Dispose() }
}

if (-not (Test-Path "$editorDir\Godot_v$version-stable_win64_console.exe")) {
    $archive = Get-Verified "Godot_v$version-stable_win64.exe.zip" $GodotInfo.editor_sha512
    Expand-Entries $archive @("Godot_v$version-stable_win64.exe", "Godot_v$version-stable_win64_console.exe") $editorDir
}
if (-not (Test-Path "$templateDir\windows_release_x86_64.exe")) {
    $archive = Get-Verified "Godot_v$version-stable_export_templates.tpz" $GodotInfo.templates_sha512
    Expand-Entries $archive @('templates/windows_release_x86_64.exe', 'templates/version.txt') $templateDir
}
Write-Host "Godot $version and the Windows export template are ready."
