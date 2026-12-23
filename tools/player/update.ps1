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
    $headers['Accept'] = 'application/octet-stream'
    Invoke-WebRequest $asset.url -Headers $headers -OutFile "$temp\new.zip" -UseBasicParsing
    if ((Get-FileHash "$temp\new.zip" -Algorithm SHA256).Hash -ne $asset.digest.Substring(7)) { throw 'The download is damaged (checksum mismatch). Try again.' }
    Expand-Archive "$temp\new.zip" "$temp\new"
    if ((Get-ExeVersion "$temp\new\PCGameHiking.exe") -ne $latest) { throw 'The downloaded game has the wrong version.' }

    if (Get-Process PCGameHiking -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $exe }) { throw 'The game is running. Close it, then run update.bat again.' }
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
