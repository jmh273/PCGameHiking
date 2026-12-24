# Installs the newest release over the copy in this folder, then starts the game. Called by update.bat.
# Saves live in %APPDATA%\PCGameHiking and are never touched. ASCII only (Windows PowerShell 5.1).
# Private repo: needs GH_TOKEN or a logged-in gh. Public repo: works without either.
# -Api is for tools\check_update.ps1: loopback addresses only, and no token is sent.
param([string]$Api = 'https://api.github.com', [switch]$NoStart)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$repo = 'jmh273/PCGameHiking'
$exe = Join-Path $PSScriptRoot 'PCGameHiking.exe'
$temp = Join-Path ([IO.Path]::GetTempPath()) ('hiking-update-' + [guid]::NewGuid().ToString('N'))

function Get-ExeVersion([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) { return [version]'0.0.0' }
    $v = (Get-Item -LiteralPath $Path).VersionInfo
    return [version]('{0}.{1}.{2}' -f $v.FileMajorPart, $v.FileMinorPart, $v.FileBuildPart)
}

# Streams the file and prints a line every 3 seconds. The built-in progress bar makes PowerShell 5.1 very slow.
# .NET drops the Authorization header when GitHub redirects to its storage.
function Save-Download([string]$Url, [hashtable]$Headers, [string]$Path) {
    $response = $null; $file = $null
    try {
        $request = [Net.HttpWebRequest][Net.WebRequest]::Create($Url)
        $request.UserAgent = $Headers['User-Agent']
        $request.Accept = 'application/octet-stream'
        if ($Headers['Authorization']) { $request.Headers['Authorization'] = $Headers['Authorization'] }
        $request.Timeout = 60000; $request.ReadWriteTimeout = 60000
        $response = $request.GetResponse()
        $total = $response.ContentLength
        $stream = $response.GetResponseStream()
        $file = [IO.File]::Create($Path)
        $buffer = New-Object byte[] 65536
        $done = [long]0; $next = 3; $clock = [Diagnostics.Stopwatch]::StartNew()
        while (($read = $stream.Read($buffer, 0, $buffer.Length)) -gt 0) {
            $file.Write($buffer, 0, $read); $done += $read
            $seconds = $clock.Elapsed.TotalSeconds
            if ($seconds -ge $next -and $total -gt 0) {
                $left = [TimeSpan]::FromSeconds([math]::Ceiling(($total - $done) * $seconds / $done))
                Write-Host ([string]::Format([Globalization.CultureInfo]::InvariantCulture, 'Downloaded {0:0} of {1:0} MB ({2}%), {3:0.0} MB/s, {4}:{5:00} left',
                    ($done / 1MB), ($total / 1MB), [math]::Floor($done * 100 / $total), ($done / 1MB / $seconds), [math]::Floor($left.TotalMinutes), $left.Seconds))
                $next = $seconds + 3
            }
        }
        if ($total -ge 0 -and $done -ne $total) { throw "got $done of $total bytes" }
    } catch {
        $reason = $_.Exception
        while ($reason.InnerException) { $reason = $reason.InnerException }
        throw "The download stopped early. Check the network and try again. ($($reason.Message))"
    } finally {
        if ($file) { $file.Close() }
        if ($response) { $response.Close() }
    }
}

try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $headers = @{ 'User-Agent' = 'PCGameHiking-updater' }
    if ($Api -ne 'https://api.github.com') {
        if ($Api -notmatch '^http://localhost:\d+$') { throw 'Only a localhost test address is accepted.' }
    } else {
        $token = $env:GH_TOKEN
        if (-not $token -and (Get-Command gh -ErrorAction SilentlyContinue)) {
            $ErrorActionPreference = 'Continue'; $token = & gh auth token 2>$null; $ErrorActionPreference = 'Stop'
        }
        if ($token) { $headers['Authorization'] = "Bearer $token" }
    }

    $local = Get-ExeVersion $exe
    Write-Host "Installed: v$local"
    try { $list = Invoke-RestMethod "$Api/repos/$repo/releases?per_page=100" -Headers $headers -TimeoutSec 60 }
    catch {
        $status = 0
        if ($_.Exception.Response) { $status = [int]$_.Exception.Response.StatusCode }
        if ($status -in 401, 403, 404) { throw "GitHub refused the request (HTTP $status). Run 'gh auth login' with an account that can see the project, then try again." }
        throw "Could not reach GitHub. Check the network and try again. ($($_.Exception.Message))"
    }
    $newest = @($list | ForEach-Object { $_ }) | Where-Object { $_.tag_name -match '^v\d+\.\d+\.\d+$' -and -not $_.draft -and -not $_.prerelease } |
        Sort-Object { [version]$_.tag_name.Substring(1) } -Descending | Select-Object -First 1
    if (-not $newest) { throw 'No release was found.' }
    $latest = [version]$newest.tag_name.Substring(1)
    Write-Host "Newest:    v$latest"
    if ($latest -le $local) { Write-Host 'Already up to date.'; if (-not $NoStart) { Start-Process $exe }; exit 0 }

    $name = "PCGameHiking-v$latest-windows-x64.zip"
    $asset = $newest.assets | Where-Object { $_.name -eq $name } | Select-Object -First 1
    if (-not $asset) { throw "Release v$latest has no $name." }
    if ($asset.digest -notmatch '^sha256:[0-9a-f]{64}$') { throw "Release v$latest has no checksum." }
    New-Item -ItemType Directory $temp | Out-Null
    Write-Host ('Downloading {0:N0} MB...' -f ($asset.size / 1MB))
    Save-Download $asset.url $headers "$temp\new.zip"
    if ((Get-FileHash "$temp\new.zip" -Algorithm SHA256).Hash -ne $asset.digest.Substring(7)) { throw 'The download is damaged (checksum mismatch). Try again.' }
    Expand-Archive "$temp\new.zip" "$temp\new"
    if ((Get-ExeVersion "$temp\new\PCGameHiking.exe") -ne $latest) { throw 'The downloaded game has the wrong version.' }

    if (Get-Process PCGameHiking -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $exe }) { throw 'The game is running. Close it, then run update.bat again.' }
    # The watch link disconnects the watch before it ends, a few seconds after the game.
    $link = Join-Path $PSScriptRoot 'watch\watch_link.exe'
    for ($i = 0; Get-Process watch_link -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $link }; $i++) {
        if ($i -ge 12) { throw 'The watch link is running. Close it, then run update.bat again.' }
        Start-Sleep 1
    }
    # The old exe is kept until every new file is in place.
    $backup = "$exe.old"
    if (Test-Path -LiteralPath $exe) { Move-Item -LiteralPath $exe $backup -Force }
    try { Copy-Item "$temp\new\*" $PSScriptRoot -Recurse -Force }
    catch {
        if (Test-Path -LiteralPath $backup) { Move-Item -LiteralPath $backup $exe -Force }
        throw "Could not replace the game files; the old version was put back. ($($_.Exception.Message))"
    }
    Remove-Item -LiteralPath $backup -Force -ErrorAction SilentlyContinue
    Write-Host "Updated to v$latest."
    if (-not $NoStart) { Start-Process $exe }
    exit 0
} catch {
    Write-Host "Update failed: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
} finally { Remove-Item $temp -Recurse -Force -ErrorAction SilentlyContinue }
