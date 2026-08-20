[CmdletBinding()]
param(
    [string]$Configuration = "Release",
    [string]$Version = "0.1.4"
)

$ErrorActionPreference = "Stop"

function Assert-NativeSuccess([string] $Step) {
    if ($LASTEXITCODE -ne 0) {
        throw "$Step failed with exit code $LASTEXITCODE."
    }
}

$repositoryRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$projectPath = Join-Path $repositoryRoot "src\LagMic.App\LagMic.App.csproj"
$artifactRoot = Join-Path $repositoryRoot "artifacts\release"
$frameworkDirectory = Join-Path $artifactRoot "LagMic-$Version-win-x64-framework"
$standaloneDirectory = Join-Path $artifactRoot "LagMic-$Version-win-x64-self-contained"

if (Test-Path -LiteralPath $artifactRoot) {
    $resolvedArtifacts = (Resolve-Path -LiteralPath $artifactRoot).Path
    $expectedArtifacts = [System.IO.Path]::GetFullPath((Join-Path $repositoryRoot "artifacts\release"))
    if ($resolvedArtifacts -ne $expectedArtifacts) {
        throw "Refusing to clean unexpected artifact path: $resolvedArtifacts"
    }

    Remove-Item -LiteralPath $resolvedArtifacts -Recurse -Force
}

New-Item -ItemType Directory -Path $frameworkDirectory -Force | Out-Null
New-Item -ItemType Directory -Path $standaloneDirectory -Force | Out-Null

dotnet restore (Join-Path $repositoryRoot "LagMic.sln")
Assert-NativeSuccess "Solution restore"
dotnet build (Join-Path $repositoryRoot "LagMic.sln") -c $Configuration --no-restore
Assert-NativeSuccess "Solution build"
dotnet test (Join-Path $repositoryRoot "LagMic.sln") -c $Configuration --no-build
Assert-NativeSuccess "Solution tests"

dotnet publish $projectPath -c $Configuration -r win-x64 --self-contained false -o $frameworkDirectory -p:Version=$Version
Assert-NativeSuccess "Framework-dependent publish"
dotnet publish $projectPath -c $Configuration -r win-x64 --self-contained true -o $standaloneDirectory -p:Version=$Version -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true
Assert-NativeSuccess "Self-contained publish"

Copy-Item -LiteralPath (Join-Path $repositoryRoot "README.md") -Destination $frameworkDirectory
Copy-Item -LiteralPath (Join-Path $repositoryRoot "LICENSE") -Destination $frameworkDirectory
Copy-Item -LiteralPath (Join-Path $repositoryRoot "THIRD-PARTY-NOTICES.md") -Destination $frameworkDirectory
Copy-Item -LiteralPath (Join-Path $repositoryRoot "README.md") -Destination $standaloneDirectory
Copy-Item -LiteralPath (Join-Path $repositoryRoot "LICENSE") -Destination $standaloneDirectory
Copy-Item -LiteralPath (Join-Path $repositoryRoot "THIRD-PARTY-NOTICES.md") -Destination $standaloneDirectory

Compress-Archive -Path "$frameworkDirectory\*" -DestinationPath (Join-Path $artifactRoot "LagMic-$Version-win-x64-framework.zip") -CompressionLevel Optimal
Compress-Archive -Path "$standaloneDirectory\*" -DestinationPath (Join-Path $artifactRoot "LagMic-$Version-win-x64-self-contained.zip") -CompressionLevel Optimal

Write-Host "Release artifacts created in $artifactRoot"
