# Checks the packaged zip: contents, clean start from another folder, version, scene, glyphs, no dev files.
# -Shots <folder>: also run in a window and save screenshots there.
param([string]$Zip, [string]$ExpectedVersion, [string]$Shots)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\common.ps1"
if (-not $ExpectedVersion) { $ExpectedVersion = Get-ProjectVersion }
if (-not $Zip) { $Zip = "$ProjectRoot\build\PCGameHiking-v$ExpectedVersion-windows-x64.zip" }
function Stop-Smoke([string]$Stage, [string]$Message) { throw "[SMOKE-$Stage] $Message" }
function Get-Listing { (Get-ChildItem $app -Recurse -File | ForEach-Object FullName | Sort-Object) -join "`n" }

$root = Join-Path ([IO.Path]::GetTempPath()) ("hiking smoke " + [guid]::NewGuid().ToString('N'))
$app = "$root\app"; $work = "$root\work"
New-Item -ItemType Directory $app, $work | Out-Null
try {
    Expand-Archive $Zip $app
    foreach ($file in 'PCGameHiking.exe', 'README.txt', 'update.bat', 'update.ps1', 'licenses\Godot-LICENSES.txt', 'licenses\NotoSansTC-OFL.txt', 'licenses\Watch-LICENSES.txt', 'watch\watch_link.exe', 'routes\yushan.zip', 'routes\qilai.zip', 'routes\qilai_north.zip', 'routes\daba.zip', 'routes\hehuan.zip', 'routes\hehuan_nw.zip', 'routes\jiaming.zip', 'routes\nanheng.zip') {
        if (-not (Test-Path "$app\$file")) { Stop-Smoke 'FILES' "missing $file" }
    }
    $before = Get-Listing
    # The game listens on a fixed port, so a watch link left running elsewhere would answer for the packaged one.
    if (Get-Process watch_link -ErrorAction SilentlyContinue) { Stop-Smoke 'WATCH' 'another watch link is running; close it first' }
    $check = Start-Process "$app\watch\watch_link.exe" -ArgumentList '--check' -WorkingDirectory $work -PassThru -WindowStyle Hidden
    $null = $check.Handle
    if (-not $check.WaitForExit(30000)) { $check.Kill(); Stop-Smoke 'WATCH' 'self check did not finish' }
    if ($check.ExitCode -ne 0) { Stop-Smoke 'WATCH' "self check failed (exit code $($check.ExitCode))" }
    $report = "$work\report.json"
    $arguments = @('--', "`"--smoke=$report`"")
    if ($Shots) { $arguments += "`"--shots=$((Resolve-Path $Shots).Path)`"" } else { $arguments = @('--headless') + $arguments }
    $process = Start-Process "$app\PCGameHiking.exe" -ArgumentList $arguments -WorkingDirectory $work -PassThru
    $null = $process.Handle
    if (-not $process.WaitForExit(120000)) { $process.Kill(); Stop-Smoke 'START' 'no result within 120 seconds' }
    if (-not (Test-Path $report)) { Stop-Smoke 'START' "main menu was not reported (exit code $($process.ExitCode))" }
    $r = Get-Content $report -Raw -Encoding UTF8 | ConvertFrom-Json

    if ($r.version -ne $ExpectedVersion) { Stop-Smoke 'VERSION' "exe reports '$($r.version)', expected '$ExpectedVersion'" }
    if ($r.scene -ne 'res://scenes/main_menu.tscn' -or -not $r.credits_visible) { Stop-Smoke 'SCENE' "scene '$($r.scene)', credits visible: $($r.credits_visible)" }
    if ($r.credits_count -lt 4) { Stop-Smoke 'CREDITS' "only $($r.credits_count) entries" }
    if ($r.trail.scene -ne 'res://scenes/trail_game.tscn' -or $r.trail.km -lt 1.7 -or $r.trail.elevation -lt 2700 -or $r.trail.stamina -ge 100 -or $r.trail.gear_kg -le 0) { Stop-Smoke 'TRAIL' "trail did not load or progress (scene '$($r.trail.scene)'); after 90 minutes: $($r.trail.km)K, stamina $($r.trail.stamina), gear $($r.trail.gear_kg) kg, $($r.trail.elevation) m" }
    if (-not $r.trail.retreat.shown -or $r.trail.retreat.score -ne 40 -or $r.trail.retreat.events -lt 3) { Stop-Smoke 'SUMMARY' "retreat did not end the trip (shown: $($r.trail.retreat.shown), score $($r.trail.retreat.score), events $($r.trail.retreat.events))" }
    $sights = 0
    foreach ($mountain in 'yushan', 'qilai', 'qilai_north', 'daba', 'hehuan', 'hehuan_nw', 'jiaming', 'nanheng') { $sights += [regex]::Matches((Get-Content -Raw -Encoding UTF8 "$PSScriptRoot\..\data\$mountain\sights.json"), '"id":').Count }
    if ($r.journal.tab -notmatch " 1/$sights`$" -or $r.journal.trips -ne 1) { Stop-Smoke 'JOURNAL' "journal shows '$($r.journal.tab)', trips $($r.journal.trips)" }
    if ($r.watch.covered) { Stop-Smoke 'MENU' 'the device state covers the settings button' }
    if (-not $r.watch.searched -or -not $r.watch.closed) { Stop-Smoke 'WATCH' "searched for a watch: $($r.watch.searched), closed afterwards: $($r.watch.closed), button '$($r.watch.text)'" }
    if ($r.explore.line -ne 'summit' -or $r.explore.height -lt 25 -or -not $r.explore.landed) { Stop-Smoke 'EXPLORE' "started at '$($r.explore.line)', drone reached $($r.explore.height) m, landed: $($r.explore.landed)" }
    if (-not $r.tour.curated -or $r.tour.scenes -lt 12 -or -not $r.tour.returned) { Stop-Smoke 'TOUR' "curated: $($r.tour.curated), scenes $($r.tour.scenes), returned: $($r.tour.returned)" }
    if ($r.font -notlike 'Noto Sans TC*' -or $r.missing_glyphs) { Stop-Smoke 'FONT' "font '$($r.font)', missing '$($r.missing_glyphs)'" }
    if ($r.user_dir.Replace('/', '\') -ne "$env:APPDATA\PCGameHiking") { Stop-Smoke 'USERDIR' $r.user_dir }
    if (-not ($r.files -like 'res://scenes/main_menu.tscn*')) { Stop-Smoke 'CONTENTS' 'file list does not contain the main menu, so it proves nothing' }
    if ($r.files -notcontains 'res://data/gear.json') { Stop-Smoke 'CONTENTS' 'missing data/gear.json in the exe' }
    $inside = @($r.files | Where-Object { $_ -match '^res://data/[^/]+/' })
    if ($inside) { Stop-Smoke 'CONTENTS' "route data in the exe: $($inside[0])" }
    if (($r.routes.ids -join ',') -ne 'yushan,qilai,qilai_north,daba,hehuan,hehuan_nw,jiaming,nanheng') { Stop-Smoke 'ROUTES' "installed: $($r.routes.ids -join ',')" }
    if (-not $r.routes.photo -or $r.routes.imported -ne 'smoke_route' -or $r.routes.error -or -not $r.routes.removed) { Stop-Smoke 'ROUTES' "photo: $($r.routes.photo), imported '$($r.routes.imported)', error '$($r.routes.error)', removed: $($r.routes.removed)" }
    $forbidden = @($r.files | Where-Object { $_ -match '^res://(addons|tests|tools|openspec|docs|build|data/source|\.git|\.claude)/|README|gutconfig|\.(pfx|p12|pem|env)$' })
    if ($forbidden) { Stop-Smoke 'CONTENTS' ("development files in the exe: " + ($forbidden[0..4] -join ', ')) }
    if ((Get-Listing) -ne $before) { Stop-Smoke 'WRITES' 'the app folder changed after running' }
    Write-Host "Smoke OK: v$($r.version), trail $([math]::Round($r.trail.km, 1))K, renderer $($r.renderer), $($r.files.Count) packed files, bluetooth $($r.watch.bluetooth)"
    # Shown only: GitHub being down must not stop a release.
    [Console]::OutputEncoding = [Text.Encoding]::UTF8
    Write-Host "Route list from GitHub: $(if ($r.routes.online) { $r.routes.online } else { 'OK' })"
} finally { Remove-Item $root -Recurse -Force -ErrorAction SilentlyContinue }
