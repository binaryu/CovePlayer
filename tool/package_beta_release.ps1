[CmdletBinding()]
param(
    # Client credentials are recoverable from distributed packages.
    [switch]$AllowClientDandanSecret,
    [switch]$AllowClientTraktSecret,
    [switch]$SkipWeb,
    [switch]$SkipWindowsInstaller,
    [string]$UpdateLogPath
)

$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$pubspecPath = Join-Path $repoRoot 'pubspec.yaml'
$versionLine = Get-Content -LiteralPath $pubspecPath |
    Where-Object { $_ -match '^version:\s*' } |
    Select-Object -First 1
if ($versionLine -notmatch '^version:\s*(?<version>\d+\.\d+\.\d+)\+(?<build>\d+)\s*$') {
    throw "无法从 $pubspecPath 读取发布版本。"
}
$semanticVersion = $Matches['version']
if ((& git -C $repoRoot rev-parse --is-shallow-repository) -ne 'false') {
    throw '发布构建需要完整 Git 历史以生成递增构建号。'
}
$commitHash = (& git -C $repoRoot rev-parse HEAD).Trim()
$commitCount = [int](& git -C $repoRoot rev-list --count HEAD)
$buildNumber = $commitCount
$buildName = "$semanticVersion-$($commitHash.Substring(0, 9))"

$appVersionPath = Join-Path $repoRoot 'lib\app\app_version.dart'
$stageLine = Get-Content -LiteralPath $appVersionPath |
    Where-Object { $_ -match "static const releaseStage = '" } |
    Select-Object -First 1
if ($stageLine -notmatch "static const releaseStage = '(?<stage>[A-Za-z0-9_-]+)';") {
    throw "无法从 $appVersionPath 读取发布阶段。"
}
$releaseStage = $Matches['stage']

$releaseName = "$buildName+$buildNumber"
$releaseDirectory = Join-Path $repoRoot "dist\CovePlayer_$releaseName"
$androidOutput = Join-Path $repoRoot 'build\app\outputs\flutter-apk'
$windowsOutput = Join-Path $repoRoot 'build\windows\x64\runner\Release'
$webOutput = Join-Path $repoRoot 'build\web'
$configPath = Join-Path $repoRoot 'config\cove_config.json'

if (-not [string]::IsNullOrWhiteSpace($UpdateLogPath) -and
    -not (Test-Path -LiteralPath $UpdateLogPath -PathType Leaf)) {
    throw "找不到更新日志文件：$UpdateLogPath"
}

if (-not (Test-Path -LiteralPath $configPath -PathType Leaf)) {
    throw "缺少本地服务配置文件：$configPath"
}
try {
    $configRoot = Get-Content -LiteralPath $configPath -Raw | ConvertFrom-Json
} catch {
    throw "无法解析本地服务配置文件：$configPath"
}
if ($null -eq $configRoot -or $configRoot -isnot [pscustomobject]) {
    throw "本地服务配置文件必须是 JSON 对象：$configPath"
}

function Get-ConfigSection {
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Root,
        [Parameter(Mandatory)]
        [string]$Name
    )
    $property = $Root.PSObject.Properties[$Name]
    if ($null -eq $property -or $null -eq $property.Value) {
        return [pscustomobject]@{}
    }
    if ($property.Value -isnot [pscustomobject]) {
        throw "配置节点必须是 JSON 对象：$Name"
    }
    return $property.Value
}

function Get-ConfigString {
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Section,
        [Parameter(Mandatory)]
        [string]$Name,
        [Parameter(Mandatory)]
        [string]$Path
    )
    $property = $Section.PSObject.Properties[$Name]
    if ($null -eq $property -or $null -eq $property.Value) {
        return ''
    }
    if ($property.Value -isnot [string]) {
        throw "配置项必须是字符串：$Path"
    }
    return $property.Value.Trim()
}

$tmdbConfig = Get-ConfigSection -Root $configRoot -Name 'tmdb'
$dandanConfig = Get-ConfigSection -Root $configRoot -Name 'dandanPlay'
$sentryConfig = Get-ConfigSection -Root $configRoot -Name 'sentry'
$simklConfig = Get-ConfigSection -Root $configRoot -Name 'simkl'
$simklClientId = Get-ConfigString -Section $simklConfig -Name 'clientId' -Path 'simkl.clientId'
$tmdbToken = Get-ConfigString -Section $tmdbConfig -Name 'readAccessToken' -Path 'tmdb.readAccessToken'
$dandanBaseUrl = Get-ConfigString -Section $dandanConfig -Name 'baseUrl' -Path 'dandanPlay.baseUrl'
if ([string]::IsNullOrWhiteSpace($dandanBaseUrl)) {
    $dandanBaseUrl = 'https://api.dandanplay.net'
}
$dandanAppId = ''
$dandanAppSecret = ''
if ($AllowClientDandanSecret) {
    $dandanAppId = Get-ConfigString -Section $dandanConfig -Name 'appId' -Path 'dandanPlay.appId'
    $dandanAppSecret = Get-ConfigString -Section $dandanConfig -Name 'appSecret' -Path 'dandanPlay.appSecret'
    if ([string]::IsNullOrWhiteSpace($dandanAppId) -or [string]::IsNullOrWhiteSpace($dandanAppSecret)) {
        throw '启用弹弹 Play 客户端凭据时必须同时配置 appId 和 appSecret。'
    }
}
$sentryDsn = Get-ConfigString -Section $sentryConfig -Name 'dsn' -Path 'sentry.dsn'
$traktClientId = ''
$traktClientSecret = ''
if ($AllowClientTraktSecret) {
    $traktConfig = Get-ConfigSection -Root $configRoot -Name 'trakt'
    $traktClientId = Get-ConfigString -Section $traktConfig -Name 'clientId' -Path 'trakt.clientId'
    $traktClientSecret = Get-ConfigString -Section $traktConfig -Name 'clientSecret' -Path 'trakt.clientSecret'
    if ([string]::IsNullOrWhiteSpace($traktClientId) -or [string]::IsNullOrWhiteSpace($traktClientSecret)) {
        throw '启用 Trakt 客户端凭据时必须同时配置 clientId 和 clientSecret。'
    }
}
$dartDefines = @(
    "--dart-define=COVE_BUILD_VERSION=$releaseName"
    "--dart-define=COVE_TMDB_READ_ACCESS_TOKEN=$tmdbToken"
    "--dart-define=COVE_DANDAN_PLAY_BASE_URL=$dandanBaseUrl"
    "--dart-define=COVE_DANDAN_PLAY_APP_ID=$dandanAppId"
    "--dart-define=COVE_DANDAN_PLAY_APP_SECRET=$dandanAppSecret"
    "--dart-define=COVE_SENTRY_DSN=$sentryDsn"
    "--dart-define=COVE_TRAKT_CLIENT_ID=$traktClientId"
    "--dart-define=COVE_TRAKT_CLIENT_SECRET=$traktClientSecret"
    "--dart-define=COVE_SIMKL_CLIENT_ID=$simklClientId"
)

$signingValues = @(
    $env:COVE_KEYSTORE_PATH,
    $env:COVE_KEYSTORE_PASSWORD,
    $env:COVE_KEY_ALIAS,
    $env:COVE_KEY_PASSWORD
)
$configuredSigningValues = @($signingValues | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
if ($configuredSigningValues.Count -ne 0 -and $configuredSigningValues.Count -ne $signingValues.Count) {
    throw 'Android 正式签名必须同时提供 COVE_KEYSTORE_PATH、COVE_KEYSTORE_PASSWORD、COVE_KEY_ALIAS 和 COVE_KEY_PASSWORD。'
}
$hasFormalAndroidSigning = $configuredSigningValues.Count -eq $signingValues.Count
if ($hasFormalAndroidSigning -and -not (Test-Path -LiteralPath $env:COVE_KEYSTORE_PATH -PathType Leaf)) {
    throw "找不到正式签名密钥库：$env:COVE_KEYSTORE_PATH"
}
$androidBuildType = 'release'
$androidAssetSuffix = if ($hasFormalAndroidSigning) { '' } else { '-test-release' }

Push-Location $repoRoot
try {
    & flutter build apk "--$androidBuildType" --target-platform android-arm,android-arm64 --split-per-abi -P force-version-code-ignoring-abi=true "--build-name=$buildName" "--build-number=$buildNumber" @dartDefines --no-pub
    if ($LASTEXITCODE -ne 0) { throw 'Android Beta Release 构建失败。' }

    & flutter build windows --release @dartDefines --no-pub
    if ($LASTEXITCODE -ne 0) { throw 'Windows Release 构建失败。' }

    if (-not $SkipWeb) {
        & flutter build web --release @dartDefines --no-pub
        if ($LASTEXITCODE -ne 0) { throw 'Web Release 构建失败。' }
    }
} finally {
    Pop-Location
}

$sources = @{
    "CovePlayer_android_${releaseName}_arm64-v8a$androidAssetSuffix.apk" = Join-Path $androidOutput "app-arm64-v8a-$androidBuildType.apk"
    "CovePlayer_android-tv_${releaseName}_armeabi-v7a$androidAssetSuffix.apk" = Join-Path $androidOutput "app-armeabi-v7a-$androidBuildType.apk"
}
$requiredSources = @($sources.Values) + @($windowsOutput)
if (-not $SkipWeb) {
    $requiredSources += $webOutput
}
$requiredSources | ForEach-Object {
    if (-not (Test-Path -LiteralPath $_)) {
        throw "缺少构建产物：$_"
    }
}

New-Item -ItemType Directory -Force -Path $releaseDirectory | Out-Null
Get-ChildItem -LiteralPath $releaseDirectory -File -Filter "CovePlayer_android*_${releaseName}_*.apk" |
    Remove-Item -Force

$assets = [System.Collections.Generic.List[string]]::new()
foreach ($entry in $sources.GetEnumerator()) {
    $destination = Join-Path $releaseDirectory $entry.Key
    Copy-Item -LiteralPath $entry.Value -Destination $destination -Force
    $assets.Add($entry.Key)
}

$windowsAsset = "CovePlayer_windows_${releaseName}_x64_portable.zip"
$windowsArchive = Join-Path $releaseDirectory $windowsAsset
if (Test-Path -LiteralPath $windowsArchive) {
    Remove-Item -LiteralPath $windowsArchive -Force
}
Add-Type -AssemblyName System.IO.Compression.FileSystem
$archive = [System.IO.Compression.ZipFile]::Open(
    $windowsArchive,
    [System.IO.Compression.ZipArchiveMode]::Create
)
try {
    $portableRoot = "CovePlayer_windows_${releaseName}_x64"
    Get-ChildItem -LiteralPath $windowsOutput -Recurse -File | ForEach-Object {
        $relative = [System.IO.Path]::GetRelativePath($windowsOutput, $_.FullName).Replace('\', '/')
        if ($relative -notmatch '(^|/)cove_config\.json$') {
            [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
                $archive,
                $_.FullName,
                "$portableRoot/$relative",
                [System.IO.Compression.CompressionLevel]::Optimal
            ) | Out-Null
        }
    }
    $archive.CreateEntry(
        "$portableRoot/CovePlayer.portable",
        [System.IO.Compression.CompressionLevel]::NoCompression
    ) | Out-Null
} finally {
    $archive.Dispose()
}
$assets.Add($windowsAsset)

if (-not $SkipWindowsInstaller) {
    $windowsInstallerAsset = "CovePlayer_windows_${releaseName}_x64_installer.exe"
    & (Join-Path $PSScriptRoot 'build_windows_installer.ps1') `
        -SourceDirectory $windowsOutput `
        -OutputDirectory $releaseDirectory `
        -AppVersion $semanticVersion `
        -OutputBaseFilename ($windowsInstallerAsset -replace '\.exe$', '')
    if ($LASTEXITCODE -ne 0) { throw 'Windows 安装包生成失败。' }
    if (-not (Test-Path -LiteralPath (Join-Path $releaseDirectory $windowsInstallerAsset) -PathType Leaf)) {
        throw "缺少 Windows 安装包：$windowsInstallerAsset"
    }
    $assets.Add($windowsInstallerAsset)
}

$webAsset = "CovePlayer_web_${releaseName}.zip"
if (-not $SkipWeb) {
    $webArchive = Join-Path $releaseDirectory $webAsset
    if (Test-Path -LiteralPath $webArchive) {
        Remove-Item -LiteralPath $webArchive -Force
    }
    Compress-Archive -Path (Join-Path $webOutput '*') -DestinationPath $webArchive -CompressionLevel Optimal
    $assets.Add($webAsset)
}

$metadataParameters = @{
    ReleaseDirectory = $releaseDirectory
    ReleaseName = $releaseName
    Version = $semanticVersion
    BuildNumber = $buildNumber
    ReleaseStage = $releaseStage
    AndroidSigning = if ($hasFormalAndroidSigning) { 'signed' } else { 'test-release' }
    IncludeWeb = (-not $SkipWeb)
    IncludeWindowsInstaller = (-not $SkipWindowsInstaller)
}
if (-not [string]::IsNullOrWhiteSpace($UpdateLogPath)) {
    $metadataParameters.UpdateLogPath = $UpdateLogPath
}
& (Join-Path $PSScriptRoot 'write_release_metadata.ps1') @metadataParameters
if ($LASTEXITCODE -ne 0) { throw '发布元数据生成失败。' }

$artifactCount = 3 + [int](-not $SkipWeb) + [int](-not $SkipWindowsInstaller)
Write-Host "已生成 $artifactCount 个发布产物、许可证清单、发布说明、发布清单和 SHA256SUMS.txt：$releaseDirectory"
