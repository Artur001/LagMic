[CmdletBinding()]
param(
    [string] $AppPath = "",
    [int] $TimeoutSeconds = 12
)

$ErrorActionPreference = 'Stop'
$repositoryRoot = Split-Path -Parent $PSScriptRoot
if (-not $AppPath) {
    $AppPath = Join-Path $repositoryRoot 'src\LagMic.App\bin\x64\Release\net8.0-windows\LagMic.exe'
}

$resolvedApp = (Resolve-Path -LiteralPath $AppPath).Path
$smokeRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("LagMic-Smoke-" + [Guid]::NewGuid().ToString('N'))
$process = $null

try {
    New-Item -ItemType Directory -Path $smokeRoot | Out-Null
    $startInfo = [System.Diagnostics.ProcessStartInfo]::new($resolvedApp)
    $startInfo.UseShellExecute = $false
    $startInfo.Environment['LOCALAPPDATA'] = $smokeRoot
    $process = [System.Diagnostics.Process]::Start($startInfo)
    if ($null -eq $process) {
        throw 'Windows did not return a LagMic process.'
    }

    $deadline = [DateTime]::UtcNow.AddSeconds($TimeoutSeconds)
    do {
        Start-Sleep -Milliseconds 100
        $process.Refresh()
        if ($process.HasExited) {
            throw "LagMic exited during startup with code $($process.ExitCode)."
        }
    } while ($process.MainWindowHandle -eq 0 -and [DateTime]::UtcNow -lt $deadline)

    if ($process.MainWindowHandle -eq 0) {
        throw "LagMic did not create its main window within $TimeoutSeconds seconds."
    }

    Start-Sleep -Seconds 2
    $process.Refresh()
    if ($process.HasExited -or -not $process.Responding) {
        throw 'LagMic stopped responding after creating its main window.'
    }

    $errors = Get-ChildItem -LiteralPath (Join-Path $smokeRoot 'LagMic\Logs') -File -ErrorAction SilentlyContinue |
        ForEach-Object { Select-String -LiteralPath $_.FullName -SimpleMatch '[ERR]' }
    if ($errors) {
        throw "LagMic wrote an error during startup: $($errors[0].Line)"
    }

    Write-Host "LagMic startup smoke test passed (PID $($process.Id), HWND $($process.MainWindowHandle))."
}
finally {
    if ($null -ne $process -and -not $process.HasExited) {
        if (-not $process.CloseMainWindow() -or -not $process.WaitForExit(3000)) {
            $process.Kill($true)
            $process.WaitForExit()
        }
    }

    if (Test-Path -LiteralPath $smokeRoot) {
        $resolvedSmokeRoot = (Resolve-Path -LiteralPath $smokeRoot).Path
        $expectedPrefix = [System.IO.Path]::GetFullPath((Join-Path ([System.IO.Path]::GetTempPath()) 'LagMic-Smoke-'))
        if ($resolvedSmokeRoot.StartsWith($expectedPrefix, [StringComparison]::OrdinalIgnoreCase)) {
            Remove-Item -LiteralPath $resolvedSmokeRoot -Recurse -Force
        }
    }
}
