# Fails unless the tag is v<project version>.
param([Parameter(Mandatory)][string]$Tag)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\common.ps1"
$version = Get-ProjectVersion
if ($Tag -cne "v$version") { throw "Tag is '$Tag', but project.godot is '$version' (expected tag 'v$version')." }
Write-Host "Tag $Tag matches project.godot."
