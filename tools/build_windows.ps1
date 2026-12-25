# Exports the release build and packs build\PCGameHiking-v<version>-windows-x64.zip.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\common.ps1"
$godot = Get-Godot
$version = Get-ProjectVersion
$build = "$ProjectRoot\build"
$stage = "$build\stage"
$zip = "$build\PCGameHiking-v$version-windows-x64.zip"
if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
if (Test-Path $zip) { Remove-Item $zip -Force }
New-Item -ItemType Directory -Force "$stage\licenses", "$stage\routes" | Out-Null

Invoke-Godot $godot @('--headless', '--import') 300 | Out-Null
$log = Invoke-Godot $godot @('--headless', '--export-release', 'Windows', "$stage\PCGameHiking.exe") 600
# Godot can report success after errors, so the log is checked too.
if ($GodotExitCode -ne 0 -or ($log -match '^(SCRIPT )?ERROR:') -or -not (Test-Path "$stage\PCGameHiking.exe")) {
    $log | Write-Host
    throw "Export failed (exit code $GodotExitCode)."
}
Invoke-Godot $godot @('--headless', '-s', 'res://tools/write_licenses.gd', '--', "$stage\licenses") 120 | Out-Null
if (-not (Test-Path "$stage\licenses\Godot-LICENSES.txt")) { throw 'Godot license file was not written.' }
# Route packs go in the zip as routes\<id>.zip. Their own releases are made by route-release.yml.
$log = Invoke-Godot $godot @('--headless', '-s', 'res://tools/pack_routes.gd', '--', "$stage\routes") 120
if ($GodotExitCode -ne 0 -or ($log -match '^(SCRIPT )?ERROR:') -or -not (Test-Path "$stage\routes\*.zip")) { $log | Write-Host; throw 'Packing the routes failed.' }
# Native tools write progress to stderr, which must not stop the script.
$ErrorActionPreference = 'Continue'
& uv run -q "$PSScriptRoot\build_watch.py" "$stage\watch" "$stage\licenses"
$watchExit = $LASTEXITCODE
$ErrorActionPreference = 'Stop'
if ($watchExit -ne 0 -or -not (Test-Path "$stage\watch\watch_link.exe")) { throw "Building the watch link failed (exit code $watchExit)." }
Copy-Item "$ProjectRoot\assets\fonts\NotoSansTC-OFL.txt" "$stage\licenses"
Copy-Item "$PSScriptRoot\player_readme.txt" "$stage\README.txt"
Copy-Item "$PSScriptRoot\player\*" $stage

$fileVersion = (Get-Item "$stage\PCGameHiking.exe").VersionInfo.FileVersion
if ($fileVersion -notmatch "^$([regex]::Escape($version))(\.0)?$") { throw "exe file version is '$fileVersion', expected $version." }
Compress-Archive -Path "$stage\*" -DestinationPath $zip
Remove-Item $stage -Recurse -Force
Write-Host "Built $zip"
