# Runs the packaged update.bat against a fake release list on this machine.
# Good update, progress lines, damaged or cut download, already up to date, game running, no usable release.
param([string]$Zip)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\common.ps1"
$version = Get-ProjectVersion
if (-not $Zip) { $Zip = "$ProjectRoot\build\PCGameHiking-v$version-windows-x64.zip" }
$root = Join-Path ([IO.Path]::GetTempPath()) ("hiking update " + [guid]::NewGuid().ToString('N'))
$app = "$root\my game"
New-Item -ItemType Directory $root, $app | Out-Null
$probe = New-Object Net.Sockets.TcpListener([Net.IPAddress]::Loopback, 0)
$probe.Start(); $port = $probe.LocalEndpoint.Port; $probe.Stop()
$api = "http://localhost:$port"
$server = Start-Job {
    param($api, $root, $zip)
    $listener = New-Object Net.HttpListener
    $listener.Prefixes.Add("$api/"); $listener.Start()
    while ($true) {
        $context = $listener.GetContext()
        if ($context.Request.Url.AbsolutePath -eq '/stop') { $context.Response.Close(); $listener.Close(); return }
        $file = $(if ($context.Request.Url.AbsolutePath -in '/zip', '/slow', '/cut') { $zip } else { "$root\releases.json" })
        $bytes = [IO.File]::ReadAllBytes($file)
        if ($file -ne $zip) { $context.Response.ContentType = 'application/json' }
        $context.Response.ContentLength64 = $bytes.Length
        if ($context.Request.Url.AbsolutePath -eq '/cut') {
            $context.Response.OutputStream.Write($bytes, 0, [int]($bytes.Length / 2)); $context.Response.Abort(); continue
        }
        if ($context.Request.Url.AbsolutePath -eq '/slow') {   # about 8 seconds
            $part = [int][math]::Ceiling($bytes.Length / 16)
            for ($at = 0; $at -lt $bytes.Length; $at += $part) {
                $context.Response.OutputStream.Write($bytes, $at, [math]::Min($part, $bytes.Length - $at)); Start-Sleep -Milliseconds 500
            }
        } else { $context.Response.OutputStream.Write($bytes, 0, $bytes.Length) }
        $context.Response.Close()
    }
} -ArgumentList $api, $root, $Zip

function Set-Releases([string]$Digest, [string]$Tag = "v$version", [string]$Path = 'zip') {
    # The newest version is not first in the list, and a newer prerelease must be ignored.
    $asset = @{ name = "PCGameHiking-$Tag-windows-x64.zip"; url = "$api/$Path"; size = (Get-Item $Zip).Length; digest = "sha256:$Digest" }
    $list = @(
        @{ tag_name = 'v0.0.2'; draft = $false; prerelease = $false; assets = @() },
        @{ tag_name = $Tag; draft = $false; prerelease = $false; assets = @($asset) },
        @{ tag_name = 'v99.0.0'; draft = $false; prerelease = $true; assets = @() })
    [IO.File]::WriteAllText("$root\releases.json", (ConvertTo-Json $list -Depth 5))
}
function Invoke-Update([string]$Case, [int]$Exit, [string]$Text, [string]$After) {
    $out = "$root\out.txt"
    # stdin is empty, so the pause after a failure returns at once.
    Set-Content "$root\empty.txt" ''
    $clock = [Diagnostics.Stopwatch]::StartNew()
    $p = Start-Process "$app\update.bat" -ArgumentList '-Api', $api, '-NoStart' -NoNewWindow -PassThru -RedirectStandardOutput $out -RedirectStandardInput "$root\empty.txt"
    $null = $p.Handle
    if (-not $p.WaitForExit(120000)) { taskkill /T /F /PID $p.Id | Out-Null; throw "[UPDATE] ${Case}: no result within 120 seconds" }
    $log = Get-Content $out -Raw
    $now = (Get-Item "$app\PCGameHiking.exe").VersionInfo.FileVersion
    if ($p.ExitCode -ne $Exit -or $log -notlike "*$Text*" -or $now -notmatch "^$([regex]::Escape($After))(\.0)?$") {
        throw "[UPDATE] ${Case}: exit $($p.ExitCode), exe $now, output: $log"
    }
    if (Test-Path "$app\PCGameHiking.exe.old") { throw "[UPDATE] ${Case}: backup left behind" }
    Write-Host "  ok: $Case ($([math]::Round($clock.Elapsed.TotalSeconds)) s)"
}
$running = $null
try {
    # A stand-in for an old install: an exe stamped 0.0.1 that just waits.
    Add-Type -OutputType ConsoleApplication -OutputAssembly "$app\PCGameHiking.exe" -TypeDefinition @'
[assembly: System.Reflection.AssemblyFileVersion("0.0.1.0")]
public class Old { public static void Main() { System.Threading.Thread.Sleep(60000); } }
'@
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $archive = [IO.Compression.ZipFile]::OpenRead($Zip)
    foreach ($name in 'update.bat', 'update.ps1') {
        $entry = $archive.GetEntry($name)
        if (-not $entry) { $archive.Dispose(); throw "[UPDATE] $name is not in the zip" }
        [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, "$app\$name")
    }
    $archive.Dispose()
    Add-Content "$app\update.ps1" '# old copy'
    Set-Content "$app\my note.txt" 'keep'
    $good = (Get-FileHash $Zip -Algorithm SHA256).Hash.ToLower()

    Set-Releases ('0' * 64)
    Invoke-Update 'damaged download changes nothing' 1 'checksum mismatch' '0.0.1'
    Set-Releases $good "v$version" 'cut'
    Invoke-Update 'cut download changes nothing' 1 'The download stopped early' '0.0.1'
    Set-Releases $good 'other-1'
    Invoke-Update 'release without the zip' 1 'has no PCGameHiking' '0.0.1'
    Set-Releases $good
    $running = Start-Process "$app\PCGameHiking.exe" -PassThru -WindowStyle Hidden
    Invoke-Update 'running game is not touched' 1 'The game is running' '0.0.1'
    $running.Kill(); $running.WaitForExit()
    Set-Releases $good "v$version" 'slow'
    Invoke-Update 'update installs the new version' 0 "Updated to v$version" $version
    $lines = @(Get-Content "$root\out.txt" | Where-Object { $_ -match '^Downloaded \d+ of \d+ MB \(\d+%\), [\d.]+ MB/s, \d+:\d\d left$' })
    if ($lines.Count -lt 2) { throw "[UPDATE] a slow download printed $($lines.Count) progress lines, expected at least 2" }
    if ((Get-Content "$app\update.ps1" -Raw) -like '*# old copy*') { throw '[UPDATE] the updater did not replace itself' }
    if (-not (Test-Path "$app\my note.txt")) { throw '[UPDATE] a file of the player was removed' }
    Invoke-Update 'second run has nothing to do' 0 'Already up to date' $version
    if (-not (Test-Path "$app\watch\watch_link.exe")) { throw '[UPDATE] the watch link was not installed' }
    if (-not (Test-Path "$app\routes\yushan.zip")) { throw '[UPDATE] the route packs were not installed' }
    Write-Host "Update OK: 0.0.1 -> $version"
} finally {
    if ($running -and -not $running.HasExited) { $running.Kill() }
    # Stop-Job alone would hang: the server is blocked waiting for a request.
    try { Invoke-WebRequest "$api/stop" -UseBasicParsing -TimeoutSec 5 | Out-Null } catch { }
    Wait-Job $server -Timeout 5 | Out-Null; Remove-Job $server -Force
    Remove-Item $root -Recurse -Force -ErrorAction SilentlyContinue
}
