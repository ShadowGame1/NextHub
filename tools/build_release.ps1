$ErrorActionPreference = 'Stop'

$projectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$requiredVariables = @(
    'NEXTHUB_APPLICATION_ID',
    'NEXTHUB_KEYSTORE_PATH',
    'NEXTHUB_KEYSTORE_PASSWORD',
    'NEXTHUB_KEY_ALIAS',
    'NEXTHUB_KEY_PASSWORD',
    'NEXTHUB_GITHUB_REPOSITORY'
)

foreach ($name in $requiredVariables) {
    if ([string]::IsNullOrWhiteSpace([Environment]::GetEnvironmentVariable($name))) {
        throw "Set $name before creating a public release."
    }
}

$applicationId = $env:NEXTHUB_APPLICATION_ID.Trim()
if ($applicationId -notmatch '^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)+$' -or
    $applicationId.StartsWith('com.example.', [System.StringComparison]::OrdinalIgnoreCase)) {
    throw 'NEXTHUB_APPLICATION_ID must be the permanent reverse-DNS app ID.'
}

$repository = $env:NEXTHUB_GITHUB_REPOSITORY.Trim()
if ($repository -notmatch '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$') {
    throw 'NEXTHUB_GITHUB_REPOSITORY must be OWNER/REPOSITORY.'
}

$keystore = (Resolve-Path -LiteralPath $env:NEXTHUB_KEYSTORE_PATH).Path
$versionLine = Get-Content -LiteralPath (Join-Path $projectRoot 'pubspec.yaml') |
    Where-Object { $_ -match '^version:\s*\d+\.\d+\.\d+\+\d+\s*$' } |
    Select-Object -First 1
if (-not $versionLine) {
    throw 'Set pubspec.yaml version to VERSION+BUILD_NUMBER before releasing.'
}
$version = [regex]::Match($versionLine, '\d+\.\d+\.\d+\+\d+').Value
$parts = $version.Split('+')
$buildName = $parts[0]
$buildNumber = $parts[1]

Push-Location $projectRoot
try {
    & flutter build apk --release `
        "--build-name=$buildName" `
        "--build-number=$buildNumber" `
        "--dart-define=NEXTHUB_GITHUB_REPOSITORY=$repository"
    if ($LASTEXITCODE -ne 0) {
        throw "Flutter release build failed with exit code $LASTEXITCODE."
    }

    $apk = Join-Path $projectRoot 'build\app\outputs\flutter-apk\app-release.apk'
    if (-not (Test-Path -LiteralPath $apk -PathType Leaf)) {
        throw 'Flutter finished without producing the expected APK.'
    }
    $releaseDirectory = Join-Path $projectRoot 'release'
    New-Item -ItemType Directory -Path $releaseDirectory -Force | Out-Null
    $releaseApk = Join-Path $releaseDirectory "Nexthub-$buildName.apk"
    Copy-Item -LiteralPath $apk -Destination $releaseApk -Force
    $hash = (Get-FileHash -LiteralPath $releaseApk -Algorithm SHA256).Hash.ToLowerInvariant()
    Write-Output "Release APK: $releaseApk"
    Write-Output "SHA-256: $hash"
}
finally {
    Pop-Location
}
