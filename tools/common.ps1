# Shared helpers. ASCII only: Windows PowerShell 5.1 misreads non-ASCII scripts without a BOM.
$ProjectRoot = Split-Path -Parent $PSScriptRoot
$GodotInfo = Get-Content "$PSScriptRoot\godot-version.json" -Raw | ConvertFrom-Json

function Get-Godot {
    # GODOT overrides the default location (setup_godot.ps1 installs to the default).
    $path = $env:GODOT
    if (-not $path) { $path = "C:\tools\godot\$($GodotInfo.version)\Godot_v$($GodotInfo.version)-stable_win64_console.exe" }
    if (-not (Test-Path $path)) { throw "Godot not found at $path. Run tools\setup_godot.ps1 first." }
    return $path
}

function Get-ProjectVersion {
    $line = Select-String -Path "$ProjectRoot\project.godot" -Pattern '^config/version="(.*)"$'
    if (-not $line) { throw 'project.godot has no config/version.' }
    $version = $line.Matches[0].Groups[1].Value
    if ($version -notmatch '^\d+\.\d+\.\d+$') { throw "project.godot version '$version' is not MAJOR.MINOR.PATCH." }
    return $version
}

function Invoke-Godot([string]$Godot, [string[]]$Arguments, [int]$TimeoutSeconds) {
    # Returns the combined output lines; throws on timeout. The exit code is in $script:GodotExitCode.
    $out = [IO.Path]::GetTempFileName(); $err = [IO.Path]::GetTempFileName()
    try {
        $quoted = (@('--path', $ProjectRoot) + $Arguments) | ForEach-Object { '"' + $_ + '"' }
        $process = Start-Process $Godot -ArgumentList $quoted -NoNewWindow -PassThru -RedirectStandardOutput $out -RedirectStandardError $err
        $null = $process.Handle
        if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
            taskkill /T /F /PID $process.Id | Out-Null
            throw "Godot timed out after $TimeoutSeconds seconds: $Arguments"
        }
        $script:GodotExitCode = $process.ExitCode
        return @(Get-Content $out -Encoding UTF8) + @(Get-Content $err -Encoding UTF8)
    } finally { Remove-Item $out, $err -ErrorAction SilentlyContinue }
}
