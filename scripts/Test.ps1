param(
    [ValidateSet('Debug', 'Release')]
    [string] $Configuration = 'Release',
    [switch] $NoRestore
)

$ErrorActionPreference = 'Stop'
$repositoryRoot = Split-Path -Parent $PSScriptRoot

# CI and low-space developer machines can keep transient NuGet data off the source drive.
if ($env:LAGMIC_BUILD_CACHE) {
    $env:NUGET_PACKAGES = Join-Path $env:LAGMIC_BUILD_CACHE 'packages'
    $env:NUGET_HTTP_CACHE_PATH = Join-Path $env:LAGMIC_BUILD_CACHE 'http-cache'
    $env:TEMP = Join-Path $env:LAGMIC_BUILD_CACHE 'temp'
    $env:TMP = $env:TEMP
    New-Item -ItemType Directory -Force $env:NUGET_PACKAGES, $env:NUGET_HTTP_CACHE_PATH, $env:TEMP | Out-Null
}

Push-Location $repositoryRoot
try {
    if (-not $NoRestore) {
        dotnet restore LagMic.sln
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    }

    dotnet build LagMic.sln --configuration $Configuration --no-restore
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

    dotnet test LagMic.sln --configuration $Configuration --no-build --no-restore
    exit $LASTEXITCODE
}
finally {
    Pop-Location
}
