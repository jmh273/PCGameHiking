# Runs GUT unit tests headless. GUT's exit code is not reliable, so the totals are parsed.
# Extra arguments go to GUT, e.g. tools/test.ps1 -gtest=res://tests/test_menu.gd
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\common.ps1"
$godot = Get-Godot
Invoke-Godot $godot @('--headless', '--import') 300 | Out-Null
$log = Invoke-Godot $godot (@('--headless', '-s', 'res://addons/gut/gut_cmdln.gd') + $args) 600
$log = $log -replace "\x1b\[[0-9;]*m", ''
$log | Write-Host
$text = $log -join "`n"
if ($text -match '(?m)^Failing Tests\s+[1-9]') { Write-Host '[TEST] failing tests'; exit 1 }
if ($text -match 'SCRIPT ERROR|Parse Error') { Write-Host '[TEST] script errors'; exit 1 }
if ($text -notmatch '(?m)^Passing Tests\s+[1-9]') { Write-Host '[TEST] no passing tests were reported'; exit 1 }
exit 0
