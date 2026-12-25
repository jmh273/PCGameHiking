# Packs and checks one route: tools\pack_route.ps1 -Id yushan [-Out build\yushan.zip]
param([Parameter(Mandatory)][string]$Id, [string]$Out)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\common.ps1"
$godot = Get-Godot
if (-not $Out) { $Out = "$ProjectRoot\build\$Id.zip" }
if (-not [IO.Path]::IsPathRooted($Out)) { $Out = Join-Path $ProjectRoot $Out }
$work = Join-Path ([IO.Path]::GetTempPath()) ('hiking-pack-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force $work, (Split-Path $Out) | Out-Null
try {
    if (-not (Test-Path "$ProjectRoot\.godot")) { Invoke-Godot $godot @('--headless', '--import') 300 | Out-Null }
    $log = Invoke-Godot $godot @('--headless', '-s', 'res://tools/pack_routes.gd', '--', $work, $Id) 120
    if ($GodotExitCode -ne 0 -or ($log -match '^(SCRIPT )?ERROR:') -or -not (Test-Path "$work\$Id.zip")) { $log | Write-Host; throw "Packing $Id failed." }
    Move-Item "$work\$Id.zip" $Out -Force
    Write-Host "Packed $Out"
} finally { Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue }
